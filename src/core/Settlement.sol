// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkData} from "../interfaces/ZEAL2Interfaces.sol";
import {ManagerAccounting} from "./ManagerAccounting.sol";
import {PoolId} from "../libraries/PoolId.sol";
import {WorkCost} from "../libraries/WorkCost.sol";
import {PoolMath as P} from "../libraries/PoolMath.sol";
import {Delivery} from "../libraries/Delivery.sol";
import {Key, IIndependentPool, LocalAccount, HopOrder, Hop} from "../interfaces/ZEAL2Interfaces.sol";

abstract contract Settlement is ManagerAccounting {
    function snapshot(bytes32 id) internal view returns (LocalAccount memory l) {
        address pool = registry[id];
        if (pool == address(0)) revert InvalidKey();
        l = IIndependentPool(pool).account(address(0));
        Key memory k = l.state.key;
        if (PoolId.id(k) != id || l.tags[0] != tags[id][k.asset0] || l.tags[1] != tags[id][k.asset1]) {
            revert BadPayment();
        }
    }

    function requireActive(LocalAccount memory l, bytes32 id, uint64 epoch) internal pure {
        if (l.state.epoch != epoch || l.state.status != 1) revert StaleEpoch(id);
    }

    // Re-read every account field and both tags after external funding.
    function unchanged(bytes32 id, LocalAccount memory beforeState) internal view {
        LocalAccount memory l = snapshot(id);
        if (keccak256(abi.encode(l)) != keccak256(abi.encode(beforeState))) revert StaleEpoch(id);
    }

    function inputSide(LocalAccount memory l, address input) internal pure returns (uint256) {
        return input == l.state.key.asset0 ? 0 : 1;
    }

    function settleHop(bytes32 op, HopOrder memory order, bytes32 id, LocalAccount memory l) internal {
        Hop memory h = order.hop;
        uint256 side = inputSide(l, h.assetIn);
        order.oldTag = l.tags[side];
        P.Fees memory fees = P.fees(order.amountIn, h.feeBps, order.ui != address(0));
        (uint256 retained,) = P.feeTag(order.oldTag, fees.pol + fees.ui);
        uint256[2] memory paid;
        paid[side] = order.amountIn - retained;
        uint256 native = h.assetIn == address(0) ? paid[side] : 0;
        uint256 beforeOutput = Delivery.funds(h.assetOut, address(this));
        arm(op, l.state.key, paid, h.assetOut == address(0) ? order.amountOut : 0);
        address pool = activePool;
        (uint32 next, uint256 fee) = IIndependentPool(pool).swapLocal{value: native}(op, order);
        disarm();
        if (Delivery.funds(h.assetOut, address(this)) != beforeOutput + order.amountOut) {
            revert TransferMismatch(h.assetOut);
        }
        nativeToPool(op, pool, native);
        if (h.assetOut != address(0)) received(op, pool, h.assetOut, order.amountOut);
        postFee(id, h.assetIn, order.amountIn, h.feeBps, order.ui, order.oldTag, next, fee);
        snapshot(id);
    }

    function committed(address token, uint256 ticks) private view {
        if (ticks > polTotal[token] - income[token]) revert BadPayment();
    }

    function exchange(bytes32 op, Hop memory h, uint256 amount) private returns (uint256 out) {
        bytes32 id = poolId(h.assetIn, h.assetOut, h.feeBps);
        LocalAccount memory l = snapshot(id);
        requireActive(l, id, h.epoch);
        uint256 side = inputSide(l, h.assetIn);
        out = P.exactIn(l.state.reserves[side], l.state.reserves[1 - side], amount, h.feeBps);
        uint256 x = surplus(h.assetIn);
        uint256 y = surplus(h.assetOut);
        committed(h.assetIn, amount * D);
        polTotal[h.assetIn] -= amount * D;
        settleHop(op, HopOrder(h, amount, out, false, address(this), address(0), false, 0), id, l);
        polTotal[h.assetOut] += out * D;
        reconcile(h.assetIn, x);
        reconcile(h.assetOut, y);
    }

    function deposit(bytes32 op, bytes32 id, uint256[2] memory budget, WorkData.Receipt memory result) private {
        LocalAccount memory l = snapshot(id);
        Key memory key = l.state.key;
        uint256[2] memory paid;
        uint256[2] memory extra;
        uint32[2] memory next;
        for (uint256 i; i < 2; ++i) {
            address token = i == 0 ? key.asset0 : key.asset1;
            extra[i] = surplus(token);
            committed(token, budget[i]);
            uint256 n;
            (paid[i], n) = P.depositTag(l.tags[i], budget[i]);
            next[i] = uint32(n);
        }
        arm(op, key, paid, 0);
        uint32[2] memory actual;
        uint256 native = key.asset0 == address(0) ? paid[0] : 0;
        (result.output, result.costs, actual) =
            IIndependentPool(activePool).depositLocal{value: native}(op, 1, budget, l.tags);
        nativeToPool(op, activePool, native);
        disarm();
        if (result.output == 0) revert BadPayment();
        for (uint256 i; i < 2; ++i) {
            address token = i == 0 ? key.asset0 : key.asset1;
            if (result.costs[i] != budget[i] || actual[i] != next[i]) revert BadPayment();
            polTotal[token] -= budget[i];
            updateTag(id, token, l.tags[i], next[i]);
            emit TagChanged(id, token, l.tags[i], next[i], paid[i], true);
            reconcile(token, extra[i]);
        }
        snapshot(id);
    }

    // No payment survives a failed peer postcondition. Pre-fund before any purchase.
    function applyWork(
        bytes32 op,
        WorkData.Request memory job,
        uint256 meter,
        address payer,
        address igra,
        address zeal,
        uint64 last
    ) internal returns (WorkData.Receipt memory result) {
        if (uint8(phase) != 7 || payer == address(0) || address(uint160(phase >> 8)) != payer) {
            revert Denied();
        }
        uint256 prior = surplus(address(0));
        uint256 ceiling = WorkCost.MAX_WORK * tx.gasprice;
        if (ceiling > free || !WorkCost.affordable(ceiling, job.useful)) revert NoProgress();
        WorkCost.mark(job.kind, job.input);
        if (job.kind < 2) {
            deposit(op, poolId(job.kind == 0 ? address(0) : igra, zeal, 50), job.budget, result);
        } else {
            if (block.timestamp == 0 || block.timestamp > type(uint64).max || !WorkCost.due(last)) revert NoProgress();
            if (!coreToken(job.output, igra, zeal) || job.input == job.output) revert InvalidRoute();
            uint256 amount = job.amount;
            address source = job.input;
            if (!coreToken(source, igra, zeal)) {
                if (free < WorkCost.PURCHASE || amount * D > availableIncome(source)) revert InvalidWitness();
                income[source] -= amount * D;
                emit Income(source, income[source]);
            }
            // Market budgets pack fee, epoch and the optional intermediate address.
            uint256 route = job.budget[0];
            if (job.budget[1] != 0) {
                address mid = address(uint160(route >> 80));
                amount = exchange(op, Hop(source, mid, uint16(route), uint64(route >> 16)), amount);
                source = mid;
                route = job.budget[1];
            }
            result.output = exchange(op, Hop(source, job.output, uint16(route), uint64(route >> 16)), amount);
            if (result.output == 0 || result.output != job.minimum) revert LimitViolation();
            if (free < WorkCost.PURCHASE && job.output == address(0)) {
                if (result.output > WorkCost.TARGET - free) revert LimitViolation();
                result.top = result.output;
                polTotal[address(0)] -= result.top * D;
                free += result.top;
                emit Refilled(true, result.top, free);
            }
        }
        // Remaining gas excludes the two ancestor holdbacks. The peer independently
        // checks this estimate against its own same-frame measurement before returning.
        uint256 measured = meter - gasleft();
        // Return the full estimate for the peer's independent meter bounds.
        result.units = measured * 55 / 100;
        uint256 g = WorkCost.clip(result.units, WorkCost.UNIT_CAP - usedUnits, WorkCost.costLimit() - usedCost, tx.gasprice);
        uint256 q = g * tx.gasprice;
        // clip bounds each addition by the corresponding checked remainder.
        unchecked { usedUnits += g; }
        bool sent;
        if (q != 0) {
            free -= q;
            assembly ("memory-safe") { sent := call(5000, payer, q, 0, 0, 0, 0) }
            if (sent) { unchecked { usedCost += q; } }
            else free += q;
        }
        reconcile(address(0), prior);
        emit Reimbursed(op, payer, measured, g, q, sent ? q : 0, sent, free);
    }

    function coreToken(address token, address igra, address zeal) private pure returns (bool) {
        return token == address(0) || token == igra || token == zeal;
    }
}
