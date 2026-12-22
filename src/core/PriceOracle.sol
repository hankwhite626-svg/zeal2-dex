// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Ratio} from "../libraries/Ratio.sol";
import {
    Hop,
    LocalAccount,
    IPoolManager,
    IIndependentPool,
    Pool,
    Sample,
    ObservationResult
} from "../interfaces/ZEAL2Interfaces.sol";
import {Observation} from "../libraries/Observation.sol";
import {PoolId} from "../libraries/PoolId.sol";
import {PoolMath} from "../libraries/PoolMath.sol";

/// @notice Stage 11.7 read-only canonical observations. No authority over users or balances.
contract PriceOracle {
    IPoolManager private immutable manager;

    constructor(IPoolManager home) {
        manager = home;
    }

    struct HistoryView {
        LocalAccount local;
        Sample cursor;
        Sample[] rows;
        Sample boundary;
        bool compact;
    }

    function evidence(bytes32 id, bool forward, uint256 side, uint128[6] memory pairs, uint256 offset)
        private
        view
        returns (uint256)
    {
        IIndependentPool pool = IIndependentPool(manager.poolAddress(id));
        (uint128[3] memory info, Sample memory cursor, Sample memory first, uint64 last) = pool.coreWindow(id);
        if (
            last == 0 || first.epoch != 1 || cursor.epoch != 1 || cursor.time > block.timestamp || last > cursor.time
                || first.time >= last || block.timestamp - last > 900 || block.timestamp - first.time < 1800
                || block.timestamp - first.time > 2700
        ) return 0;
        uint128[2] memory reserves = [info[0], info[1]];
        ObservationResult memory r =
            Observation.evaluate(first, cursor, reserves, reserves, forward, uint64(block.timestamp));
        if (!r.valid) return 0;
        pairs[offset] = info[offset == 0 ? 0 : 1 - side];
        pairs[offset + 1] = info[offset == 0 ? 1 : side];
        pairs[offset + 2] = info[2];
        return r.rawRatioX128;
    }

    function allocation() external view returns (uint256 anchor, uint256 bridge, uint128[6] memory pairs) {
        (,, address igra, address zeal, bool active, bytes32 a, bytes32 b,,,,,,,,) = manager.protocolConfig();
        if (!active || block.timestamp > type(uint64).max) return (0, 0, pairs);
        anchor = evidence(a, false, 0, pairs, 0);
        if (anchor != 0) {
            bridge = evidence(b, igra < zeal, igra < zeal ? 1 : 0, pairs, 3);
        }
    }

    function consult(bytes32 id, uint64 epoch, bool zeroForOne, uint32 window)
        external
        view
        returns (ObservationResult memory)
    {
        if (window != 1800) return Observation.invalid(7);
        HistoryView[2] memory history;
        return canonical(history, id, epoch, zeroForOne);
    }

    function canonical(HistoryView[2] memory history, bytes32 id, uint64 epoch, bool zeroForOne)
        private
        view
        returns (ObservationResult memory)
    {
        if (block.timestamp > type(uint64).max) return Observation.invalid(7);
        (,,,, bool active, bytes32 a, bytes32 b,,,,,,,,) = manager.protocolConfig();
        if (!active) return Observation.invalid(1);
        if (id != a && id != b) return Observation.invalid(7);
        IIndependentPool pool = IIndependentPool(manager.poolAddress(id));
        HistoryView memory leg = history[id == a ? 0 : 1];
        if (leg.local.state.status == 0) leg.local = pool.account(address(0));
        Pool memory p = leg.local.state;
        if (p.epoch != epoch || p.status != 1) return Observation.invalid(2);
        if (id == a) return nativePair(history[0], pool, p, a, zeroForOne);
        IIndependentPool anchor = IIndependentPool(manager.poolAddress(a));
        if (history[0].local.state.status == 0) history[0].local = anchor.account(address(0));
        ObservationResult memory support = nativePair(history[0], anchor, history[0].local.state, a, false);
        if (!support.valid) return support;
        return observe(history[1], pool, p, b, zeroForOne, p.reserves);
    }

    function nativePair(HistoryView memory data, IIndependentPool pool, Pool memory p, bytes32 id, bool direction)
        private
        view
        returns (ObservationResult memory)
    {
        if (p.status != 1) return Observation.invalid(2);
        return observe(data, pool, p, id, direction, p.reserves);
    }

    function observe(
        HistoryView memory data,
        IIndependentPool pool,
        Pool memory p,
        bytes32 id,
        bool direction,
        uint128[2] memory opening
    ) private view returns (ObservationResult memory) {
        if (PoolId.id(p.key) != id) return Observation.invalid(7);
        if (data.compact) {
            if (data.cursor.epoch == 0) {
                (uint128[3] memory info, Sample memory cursor, Sample memory first, uint64 last) = pool.coreWindow(id);
                if (
                    info[0] != p.reserves[0] || info[1] != p.reserves[1] || info[2] != p.supply || p.epoch != 1
                        || first.epoch != 1 || cursor.epoch != 1
                ) return Observation.invalid(2);
                if (last == 0 || cursor.time > block.timestamp || last > cursor.time || first.time >= last) {
                    return Observation.invalid(1);
                }
                if (block.timestamp - last > 900) return Observation.invalid(4);
                if (block.timestamp - first.time < 1800 || block.timestamp - first.time > 2700) {
                    return Observation.invalid(3);
                }
                data.cursor = cursor;
                data.boundary = first;
            }
            return
                Observation.evaluate(
                    data.boundary, data.cursor, opening, p.reserves, direction, uint64(block.timestamp)
                );
        }
        if (data.rows.length == 0) {
            uint32 count;
            (data.cursor,, count,) = pool.priceHead();
            data.rows = windowRows(pool, p.epoch, count);
        }
        if (data.cursor.epoch != p.epoch) return Observation.invalid(2);
        return Observation.read(data.rows, data.cursor, opening, p.reserves, direction, uint64(block.timestamp));
    }

    // Use the latest two strictly interior timestamps and the last eligible starting sample.
    // samplePage offsets are chronological even after ring wrap. No search touches a different epoch.
    function windowRows(IIndependentPool pool, uint64 epoch, uint32 count) private view returns (Sample[] memory rows) {
        if (count <= 5) {
            (rows,,) = pool.samplePage(epoch, 0, 5);
            return rows;
        }
        (Sample[] memory last,,) = pool.samplePage(epoch, count - 3, 3);
        uint256 offset = last[2].time == block.timestamp ? 0 : 1;
        // If one of the three newest samples qualifies, these rows contain the latest start.
        if (uint256(last[0].time) + 1800 <= block.timestamp) return last;
        // Samples are at least 60 seconds apart. Probe the dense-ring boundary first.
        // Use the fast result only when both timestamps bracket the requested cut.
        if (count >= 31) {
            uint32 distance = uint32((uint256(last[2].time) + 1800 - block.timestamp + 59) / 60);
            uint32 guess = count - 1 - distance;
            (Sample[] memory near,,) = pool.samplePage(epoch, guess, 2);
            if (uint256(near[0].time) + 1800 <= block.timestamp && uint256(near[1].time) + 1800 > block.timestamp) {
                rows = new Sample[](3);
                rows[0] = near[0];
                rows[1] = last[offset];
                rows[2] = last[offset + 1];
                return rows;
            }
        }
        uint32 lo;
        uint32 hi = count - 3;
        rows = new Sample[](3);
        rows[1] = last[offset];
        rows[2] = last[offset + 1];
        while (lo < hi) {
            uint32 mid = (lo + hi) / 2;
            (Sample[] memory one,,) = pool.samplePage(epoch, mid, 1);
            if (uint256(one[0].time) + 1800 <= block.timestamp) {
                rows[0] = one[0];
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        if (lo == 0) return last;
    }

    function valueInIKAS(address asset, uint256 ticks, Hop[] calldata path)
        external
        view
        returns (bool valid, uint256 baseDown, uint8 reason)
    {
        if (asset == address(0)) {
            if (path.length != 0) return (false, 0, 7);
            return (true, ticks / PoolMath.D, 0);
        }
        if (
            path.length == 0 || path.length > 2 || path[0].assetIn != asset
                || path[path.length - 1].assetOut != address(0)
        ) return (false, 0, 7);
        HistoryView[2] memory history;
        (uint256[2] memory prices, uint8 errorCode) = pathPrices(history, path);
        if (errorCode != 0) return (false, 0, errorCode);
        (valid, baseDown) = Ratio.scale(ticks, prices[0], prices[1], uint64(PoolMath.D), false);
        if (!valid) reason = 7;
    }

    function pathPrices(HistoryView[2] memory history, Hop[] calldata path)
        private
        view
        returns (uint256[2] memory prices, uint8 reason)
    {
        prices[1] = 1 << 128;
        if (path.length == 2 && (path[0].assetOut != path[1].assetIn || path[0].assetIn == path[1].assetOut)) {
            return (prices, 7);
        }
        for (uint256 i; i < path.length; ++i) {
            Hop calldata h = path[i];
            if (h.assetIn == h.assetOut || h.feeBps != 50) return (prices, 7);
            bytes32 id = manager.poolId(h.assetIn, h.assetOut, h.feeBps);
            ObservationResult memory r = canonical(history, id, h.epoch, h.assetIn < h.assetOut);
            if (!r.valid) return (prices, r.reason);
            prices[i] = r.rawRatioX128;
        }
    }

    /// @dev The returned bound certifies only the requested size. Requote any smaller instruction.
    function checkRoute(Hop[] calldata path, uint256 amountIn)
        external
        view
        returns (bool valid, uint256 maxSafeInput, uint256 minOutput, uint8 reason)
    {
        if (amountIn == 0 || path.length == 0 || path.length > 2) return (false, 0, 0, 7);
        HistoryView[2] memory history;
        history[0].compact = true;
        history[1].compact = true;
        (uint256[2] memory prices, uint8 code) = pathPrices(history, path);
        if (code != 0) return (false, 0, 0, code);
        uint256 amount = amountIn;
        uint256 factor = 99;
        uint64 denominator = 100;
        for (uint256 i; i < path.length; ++i) {
            (amount, code) = project(history, path[i], amount, path.length == 1 ? 50 : 25);
            if (code != 0) return (false, 0, 0, code);
            factor *= 10000 - path[i].feeBps;
            denominator *= 10000;
        }
        // project has bounded the input by the uint128 reserve capacity.
        (bool ok, uint256 net) = Ratio.scale(amountIn * factor, prices[0], prices[1], denominator, true);
        (bool grossOk, uint256 gross) = Ratio.scale(amountIn * 98, prices[0], prices[1], 100, true);
        if (!ok || !grossOk) return (false, 0, 0, 7);
        minOutput = net > gross ? net : gross;
        if (amount < minOutput || minOutput == 0) return (false, 0, 0, 6);
        return (true, amountIn, minOutput, 0);
    }

    function project(HistoryView[2] memory history, Hop calldata h, uint256 amount, uint256 impact)
        private
        view
        returns (uint256, uint8)
    {
        // pathPrices has validated both distinct permanent pools in this same static call.
        HistoryView memory leg = history[h.assetIn == address(0) || h.assetOut == address(0) ? 0 : 1];
        LocalAccount memory local = leg.local;
        Pool memory p = local.state;
        uint256 i = h.assetIn < h.assetOut ? 0 : 1;
        uint256 x = p.reserves[i];
        uint256 y = p.reserves[1 - i];
        uint256 fee = h.feeBps;
        uint256 d = PoolMath.D;
        uint256 cap = 10000 * x * impact / (d * (10000 - fee) * (10000 - impact));
        if (amount > cap || amount > (type(uint128).max - x) / (d - 5 * (fee / 2))) return (0, 5);
        uint256 net = amount * (d - 25 * fee);
        uint256 output = y * net / (x + net) / d;
        if (output == 0) return (0, 7);
        uint128[2] memory opening = [p.reserves[0], p.reserves[1]];
        p.reserves[i] = uint128(PoolMath.settled(x, amount, fee));
        p.reserves[1 - i] = uint128(y - output * d);
        // The two permanent core pools cannot close and have no prior-epoch PLL.
        if (local.prior[0] != 0 || local.prior[1] != 0 || local.current[i] > type(uint256).max - amount * fee) {
            return (0, 7);
        }
        // Internal conversions have no UI recipient, so the pool keeps 4% for PLL.
        local.current[i] += amount * fee;
        PoolMath.Mint memory paired =
            PoolMath.mint(p.reserves[0], p.reserves[1], p.supply, local.current[0], local.current[1], false);
        p.reserves[0] += uint128(paired.x);
        p.reserves[1] += uint128(paired.y);
        ObservationResult memory post =
            Observation.evaluate(leg.boundary, leg.cursor, opening, p.reserves, i == 0, uint64(block.timestamp));
        return (post.valid ? output : 0, post.reason);
    }
}
