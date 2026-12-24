// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {ILog} from "../interfaces/ZEAL2Interfaces.sol";
import {Admission} from "../libraries/Admission.sol";
import {Opening} from "../libraries/Opening.sol";
import {PoolMath} from "../libraries/PoolMath.sol";

/// @dev Subledger of committed POL. No independent withdrawal right or external transfer.
abstract contract Inventory is ILog {
    struct Cell {
        uint256 processing;
        uint256 ready;
    }
    mapping(address => Cell) internal cells;
    // Native A, ZEAL A, IGRA B, ZEAL B.
    uint256[4] internal locked;
    // One nonfinancial slot. The scheduler has already touched it before admission.
    uint8 internal rotation;
    uint64 internal maturityA;
    uint64 internal maturityB;

    function stock(address asset) external view returns (uint256 processing, uint256 ready) {
        Cell storage c = cells[asset];
        return (c.processing, c.ready);
    }

    function reserved() external view returns (uint256[4] memory amounts) {
        return locked;
    }

    function report(bytes32 op, address asset) internal {
        Cell storage c = cells[asset];
        emit StockState(op, asset, c.processing, c.ready);
    }

    function credit(bytes32 op, address asset, uint256 ticks) internal {
        cells[asset].processing += ticks;
        report(op, asset);
    }

    // Refill and exchange both spend processing inventory before ready surplus.
    function spendStock(bytes32 op, address asset, uint256 ticks) internal {
        Cell storage c = cells[asset];
        if (ticks > c.processing) {
            c.ready -= ticks - c.processing;
            c.processing = 0;
        } else {
            c.processing -= ticks;
        }
        report(op, asset);
    }

    function prepare(bytes32 op, address[4] memory assets, uint8 kind) internal returns (bool moved) {
        for (uint256 i; i < 3; ++i) {
            Cell storage c = cells[assets[i]];
            if (c.processing == 0 && c.ready == 0) return false;
        }
        for (uint256 i; i < 3; ++i) {
            Cell storage c = cells[assets[i]];
            if (c.processing == 0) continue;
            if (!moved) emit GroupOpen(op, kind);
            moved = true;
            c.ready += c.processing;
            c.processing = 0;
            report(op, assets[i]);
        }
    }

    // Value in native ticks. Preserve fractions until both components have been added.
    function value(uint256 left, uint256 zeal, uint256 anchor, uint256 bridge, bool native, bool ceil)
        internal
        pure
        returns (uint256 v)
    {
        Opening.Total memory t;
        if (native) {
            t.base = left / PoolMath.D;
            t.remainder = left % PoolMath.D;
        } else if (!Opening.include(t, left, bridge, anchor)) {
            revert Capacity();
        }
        if (!Opening.include(t, zeal, 1 << 128, anchor)) revert Capacity();
        v = t.base * PoolMath.D + t.remainder;
        if (ceil && t.fraction != 0) ++v;
        if (v > type(uint128).max) revert Capacity();
    }

    function proposal(uint256[3] memory available, Admission.Pair[2] memory pairs, uint256 anchor, uint256 bridge)
        internal
        pure
        returns (uint256[4] memory amounts)
    {
        if (anchor == 0 || bridge == 0) return amounts;
        // Upper reserve valuations and a common lower budget. Never round a leg up.
        uint256[2] memory weight;
        uint256 target = (available[0] + value(available[1], available[2], anchor, bridge, false, false)) / 2;
        if (target > type(uint128).max) revert Capacity();
        uint256 demand;
        for (uint256 i; i < 2; ++i) {
            Admission.Pair memory p = pairs[i];
            if (p.x == 0 || p.zeal == 0 || available[i] > type(uint128).max) revert Capacity();
            weight[i] = value(p.x, p.zeal, anchor, bridge, i == 0, true);
            uint256 cap = available[i] * weight[i] / p.x;
            if (cap < target) target = cap;
        }
        for (uint256 i; i < 2; ++i) {
            demand += PoolMath.ceilDiv(target * pairs[i].zeal, weight[i]);
        }
        if (demand > available[2]) target = target * available[2] / demand;
        for (uint256 i; i < 2; ++i) {
            amounts[2 * i] = target * pairs[i].x / weight[i];
            amounts[2 * i + 1] = target * pairs[i].zeal / weight[i];
        }
        // Reject disproportionate truncation on tiny pools or extreme prices.
        for (uint256 i; i < 2; ++i) {
            uint256 actual = value(amounts[2 * i], amounts[2 * i + 1], anchor, bridge, i == 0, false);
            if (actual > target || target - actual > value(1, 1, anchor, bridge, i == 0, true)) {
                return [uint256(0), 0, 0, 0];
            }
        }
    }

    function reserve(
        bytes32 op,
        address[4] memory assets,
        uint8 kind,
        Admission.Pair[2] memory pairs,
        uint256 anchor,
        uint256 bridge
    ) internal returns (bool) {
        uint256[3] memory available = [cells[assets[0]].ready, cells[assets[2]].ready, cells[assets[1]].ready];
        uint256[4] memory amounts = proposal(available, pairs, anchor, bridge);
        if (!Admission.passes(pairs, amounts, anchor, bridge)) return false;
        if (block.timestamp >= type(uint64).max) revert Capacity();
        emit GroupOpen(op, kind);
        if (locked[0] == 0 && locked[1] == 0) maturityA = uint64(block.timestamp + 1);
        if (locked[2] == 0 && locked[3] == 0) maturityB = uint64(block.timestamp + 1);
        cells[assets[0]].ready -= amounts[0];
        cells[assets[1]].ready -= amounts[1] + amounts[3];
        cells[assets[2]].ready -= amounts[2];
        for (uint256 i; i < 4; ++i) {
            locked[i] += amounts[i];
        }
        for (uint256 i; i < 3; ++i) {
            report(op, assets[i]);
        }
        emit Reserved(op, amounts, anchor, bridge);
        return true;
    }

    // Recompute the exact physical mint before reducing either reservation leg.
    function debit(bytes32 op, uint8 core, Admission.Pair memory p, uint128 minted, uint256[2] memory actual) internal {
        if (core > 1 || block.timestamp < (core == 0 ? maturityA : maturityB) || minted == 0) revert NoProgress();
        uint256 i = 2 * core;
        PoolMath.Mint memory m = PoolMath.mint(p.x, p.zeal, p.supply, locked[i], locked[i + 1], false);
        if (m.shares != minted || m.x != actual[0] || m.y != actual[1]) revert BadPayment();
        locked[i] -= m.x;
        locked[i + 1] -= m.y;
        emit Debited(op, core, m.x, m.y);
    }
}
