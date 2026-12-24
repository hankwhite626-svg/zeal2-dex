// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Work} from "../libraries/Work.sol";
import {Opening} from "../libraries/Opening.sol";
import {WorkCost} from "../libraries/WorkCost.sol";
import {IPOLManager, WorkData, Leg, Hints, ILog} from "../interfaces/ZEAL2Interfaces.sol";
import {Ratio} from "../libraries/Ratio.sol";
import {
    Hop,
    IPoolManager,
    IIndependentPool,
    Pool,
    Sample,
    ObservationResult
} from "../interfaces/ZEAL2Interfaces.sol";
import {Observation} from "../libraries/Observation.sol";
import {PoolId} from "../libraries/PoolId.sol";
import {PoolMath} from "../libraries/PoolMath.sol";

/// @notice Internal observations and bounded route discovery. No transfer authority.
contract PriceOracle {
    IPoolManager private immutable manager;

    constructor(IPoolManager home) {
        manager = home;
    }

    function validWindow(Sample memory first, Sample memory cursor, uint64 last, uint64 epoch)
        private view returns (bool)
    {
        return last != 0 && first.epoch == epoch && cursor.epoch == epoch && cursor.time <= block.timestamp
            && last <= cursor.time && first.time < last && block.timestamp - last <= 900
            && block.timestamp - first.time >= 1800 && block.timestamp - first.time <= 2700;
    }

    function evidence(bytes32 id, bool forward, uint256 side, uint128[6] memory pairs, uint256 offset)
        private
        view
        returns (uint256)
    {
        IIndependentPool pool = IIndependentPool(manager.poolAddress(id));
        (uint128[3] memory info, Sample memory cursor, Sample memory first, uint64 last) = pool.coreWindow(id);
        if (!validWindow(first, cursor, last, 1)) return 0;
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
        return canonical(id, epoch, zeroForOne);
    }

    function canonical(bytes32 id, uint64 epoch, bool zeroForOne)
        private
        view
        returns (ObservationResult memory)
    {
        if (block.timestamp > type(uint64).max) return Observation.invalid(7);
        (,,,, bool active, bytes32 a, bytes32 b,,,,,,,,) = manager.protocolConfig();
        if (!active) return Observation.invalid(1);
        // Only core B requires the additional anchor check.
        if (id != b) return ordinary(id, epoch, zeroForOne);
        IIndependentPool pool = IIndependentPool(manager.poolAddress(b));
        Pool memory p = pool.account(address(0)).state;
        if (p.epoch != epoch || p.status != 1) return Observation.invalid(2);
        // Check B before its A support to preserve the first invalid reason.
        IIndependentPool anchor = IIndependentPool(manager.poolAddress(a));
        Pool memory support = anchor.account(address(0)).state;
        if (support.status != 1) return Observation.invalid(2);
        ObservationResult memory r = observe(anchor, support, a, false);
        if (!r.valid) return r;
        return observe(pool, p, b, zeroForOne);
    }

    function ordinary(bytes32 id, uint64 epoch, bool direction) private view returns (ObservationResult memory) {
        address target = manager.poolAddress(id);
        if (target == address(0)) return Observation.invalid(7);
        IIndependentPool pool = IIndependentPool(target);
        Pool memory p = pool.account(address(0)).state;
        if (p.status != 1 || p.epoch != epoch) return Observation.invalid(2);
        return observe(pool, p, id, direction);
    }

    function observe(IIndependentPool pool, Pool memory p, bytes32 id, bool direction)
        private view returns (ObservationResult memory)
    {
        if (PoolId.id(p.key) != id) return Observation.invalid(7);
        (Sample memory cursor,, uint32 count,) = pool.priceHead();
        Sample[] memory rows = windowRows(pool, p.epoch, count);
        if (cursor.epoch != p.epoch) return Observation.invalid(2);
        return Observation.read(rows, cursor, p.reserves, p.reserves, direction, uint64(block.timestamp));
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
        rows = new Sample[](3);
        rows[1] = last[offset];
        rows[2] = last[offset + 1];
        // Samples are at least 60 seconds apart. Probe the dense-ring boundary first.
        // Use the fast result only when both timestamps bracket the requested cut.
        if (count >= 31) {
            uint32 distance = uint32((uint256(last[2].time) + 1800 - block.timestamp + 59) / 60);
            uint32 guess = count - 1 - distance;
            (Sample[] memory near,,) = pool.samplePage(epoch, guess, 2);
            if (uint256(near[0].time) + 1800 <= block.timestamp && uint256(near[1].time) + 1800 > block.timestamp) {
                rows[0] = near[0];
                return rows;
            }
        }
        uint32 lo;
        uint32 hi = count - 3;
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
        (uint256[2] memory prices, uint8 errorCode) = pathPrices(path);
        if (errorCode != 0) return (false, 0, errorCode);
        (valid, baseDown) = Ratio.scale(ticks, prices[0], prices[1], uint64(PoolMath.D), false);
        if (!valid) reason = 7;
    }

    function pathPrices(Hop[] calldata path)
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
            if (h.assetIn == h.assetOut || (h.feeBps != 20 && h.feeBps != 50 && h.feeBps != 100)) return (prices, 7);
            bytes32 id = manager.poolId(h.assetIn, h.assetOut, h.feeBps);
            ObservationResult memory r = ordinary(id, h.epoch, h.assetIn < h.assetOut);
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
        if (path.length == 2 && (path[0].assetOut != path[1].assetIn || path[0].assetIn == path[1].assetOut)) {
            return (false, 0, 0, 7);
        }
        uint256 amount = amountIn;
        for (uint256 i; i < path.length; ++i) {
            Hop calldata h = path[i];
            if (h.assetIn == h.assetOut || (h.feeBps != 20 && h.feeBps != 50 && h.feeBps != 100)) return (false, 0, 0, 7);
            Leg memory l = probe(manager.poolId(h.assetIn, h.assetOut, h.feeBps), h.assetIn);
            if (l.hop.epoch != h.epoch) return (false, 0, 0, 2);
            if (l.price == 0) return (false, 0, 0, 7);
            if (amount > (type(uint128).max - l.x) / (PoolMath.D - 5 * (h.feeBps / 2))) {
                return (false, 0, 0, 5);
            }
            amount = quoteLeg(l, amount);
            if (amount == 0) return (false, 0, 0, 7);
        }
        return (true, amountIn, amount, 0);
    }

    // Only route identities survive a page. No stored price or amount grants authority.
    struct Cursor {
        uint64 first;
        uint64 second;
        uint64 endFirst;
        uint64 endSecond;
    }

    struct Path {
        address token;
        bytes32 first;
        bytes32 second;
        uint64 epoch1;
        uint64 epoch2;
    }

    struct Basket {
        Work.Market market;
        uint256[3] balance;
        uint256 core;
    }

    struct Sale {
        WorkData.Request job;
        uint256 inventory;
        uint256 score;
        Path path;
    }
    mapping(address => Cursor) private pages;
    uint128 private nextAsset;
    uint128 private endAsset;
    Path[7] private cache;
    uint256 private head;
    bool private selected;

    event Page(address indexed token, uint256 next, uint256 first, uint256 second, uint256 probes, bytes32 winner);

    function readLeg(bytes32 id, address input) external view returns (Leg memory l) {
        IIndependentPool pool = IIndependentPool(manager.poolAddress(id));
        uint128[2] memory reserves;
        Sample memory cursor;
        Sample memory first;
        uint64 last;
        (l.hop, reserves, cursor, first, last) = pool.legWindow(id, input);
        if (!validWindow(first, cursor, last, l.hop.epoch)) return l;
        uint256 i = input < l.hop.assetOut ? 0 : 1;
        ObservationResult memory r =
            Observation.evaluate(first, cursor, reserves, reserves, i == 0, uint64(block.timestamp));
        if (r.valid) l.price = r.rawRatioX128;
        l.x = reserves[i];
        l.y = reserves[1 - i];
    }

    function probe(bytes32 id, address input) private view returns (Leg memory l) {
        try this.readLeg{gas: 120000}(id, input) returns (Leg memory r) {
            return r;
        }
            catch {}
    }

    // Registered first legs are unique within a token page. Shared bridge
    // legs can recur across fee tiers and different assets in the same call.
    struct Bridges {
        bytes32[10] ids;
        Leg[10] legs;
        uint256 count;
    }

    function bridgeLeg(Bridges memory seen, bytes32 id, address input)
        private view returns (Leg memory leg, uint256 reads)
    {
        for (uint256 i; i < seen.count; ++i) {
            if (seen.ids[i] == id && seen.legs[i].hop.assetIn == input) return (seen.legs[i], 0);
        }
        leg = probe(id, input);
        seen.ids[seen.count] = id;
        seen.legs[seen.count++] = leg;
        reads = 1;
    }

    function basket(address pol, address igra, address zeal, bool nativeOnly) private view returns (Basket memory b) {
        b.market.asset = [address(0), igra, zeal];

        for (uint256 i; i < 3; i++) {
            address a = b.market.asset[i];
            (uint256 p, uint256 r) = IPOLManager(pol).stock(a);
            b.balance[i] = p + r + manager.availableIncome(a);
        }
        if (nativeOnly && b.balance[1] == 0) {
            (,,,,, bytes32 a,,,,,,,,,) = manager.protocolConfig();
            b.market.anchor = evidence(a, false, 0, b.market.pair, 0);
        } else {
            (b.market.anchor, b.market.bridge, b.market.pair) = this.allocation();
        }
        (b.core,) = Opening.evaluate(b.balance, b.balance, b.market.anchor, b.market.bridge);
    }

    function indexOf(Work.Market memory m, address asset) private pure returns (uint256) {
        for (uint256 i; i < 3; i++) {
            if (asset == m.asset[i]) return i;
        }
        return 3;
    }

    // Four Q128 factors. Multiply into five words before discarding exactly 512 bits.
    function normalized(uint256 n, uint256[4] memory prices, uint256 divisor) internal pure returns (uint256) {
        if (prices[2] == Work.Q && prices[3] == Work.Q) {
            (bool ok, uint256 value) = Ratio.scale(n, prices[0], prices[1], uint64(divisor), false);
            return ok ? value : 0;
        }
        uint256[5] memory words;
        words[0] = n;
        for (uint256 i; i < 4; i++) {
            uint256 carry;
            for (uint256 j; j <= i; j++) {
                (uint256 hi, uint256 lo) = Ratio.product(words[j], prices[i]);
                unchecked {
                    words[j] = lo + carry;
                    carry = hi + (words[j] < lo ? 1 : 0);
                }
            }
            words[i + 1] = carry;
        }
        if (words[4] != 0 || words[3] != 0) return 0;
        return words[2] / divisor;
    }

    function quoteLeg(Leg memory l, uint256 amount) private pure returns (uint256) {
        uint256 net = amount * (PoolMath.D - 25 * l.hop.feeBps);
        return l.y * net / (l.x + net) / PoolMath.D;
    }

    function demand(Basket memory b, uint256 total, uint256 j) private pure returns (uint256) {
        if (total > type(uint128).max / PoolMath.D) return 0;
        uint256 target;
        for (uint256 i; i < 2; i++) {
            if (j != 2 && i != j) continue;
            uint256 x = b.market.pair[i * 3];
            uint256 z = b.market.pair[i * 3 + 1];
            Opening.Total memory t;
            if (
                !Opening.include(t, x, i == 0 ? Work.Q : b.market.bridge, i == 0 ? Work.Q : b.market.anchor)
                    || !Opening.include(t, z, Work.Q, b.market.anchor)
            ) return 0;
            if (t.base == 0 || t.base > type(uint128).max) return 0;
            uint256 weight = t.base + ((t.remainder | t.fraction) == 0 ? 0 : 1);
            target += (j == 2 ? z : x) * (total / 2) / weight;
        }
        return target > b.balance[j] ? (target - b.balance[j]) / PoolMath.D : 0;
    }

    function evaluateSale(Basket memory b, Path memory path, Leg memory a, Leg memory c, uint256 ticks, bool inventoryOnly)
        private
        pure
        returns (Sale memory s)
    {
        bool two = path.second != 0;
        if (a.price == 0 || (two && c.price == 0)) return s;
        address output = two ? c.hop.assetOut : a.hop.assetOut;
        uint256 j = indexOf(b.market, output);
        if (j == 3 || (j != 0 && b.market.bridge == 0)) return s;
        uint256[4] memory price = [
            a.price, two ? c.price : Work.Q, j == 1 ? b.market.bridge : Work.Q, j == 0 ? Work.Q : b.market.anchor
        ];
        uint256 v = normalized(ticks, price, PoolMath.D);
        if (!Opening.meetsMinimum(v) || v > type(uint128).max) return s;
        s.inventory = v;
        path.epoch1 = a.hop.epoch;
        path.epoch2 = c.hop.epoch;
        s.path = Path(path.token, path.first, path.second, path.epoch1, path.epoch2);
        if (inventoryOnly) return s;
        uint256 need = demand(b, b.core + v, j);
        if (need == 0) return s;
        uint256 cap = two ? Work.limit(c.x, c.y, need, c.hop.feeBps) : need;
        cap = Work.limit(a.x, a.y, cap, a.hop.feeBps);
        if (cap > ticks / PoolMath.D) cap = ticks / PoolMath.D;
        uint256 input = normalized(cap, price, 1);
        if (input == 0) return s;
        uint256 out = quoteLeg(a, cap);
        if (two) out = quoteLeg(c, out);
        if (out == 0 || out > need) return s;
        s.score = normalized(out, [Work.Q, Work.Q, price[2], price[3]], 1);
        if (!Opening.meetsOutput(s.score)) {
            s.score = 0;
            return s;
        }
        s.job = WorkData.Request(
            2,
            path.token,
            output,
            cap,
            out,
            [Work.pack(a.hop), two ? Work.pack(c.hop) : 0],
            WorkCost.basis(input, s.score)
        );
    }

    function wins(Sale memory s, Sale memory best) private pure returns (bool) {
        if (s.inventory == 0) return false;
        if (best.inventory == 0) return true;
        if (s.score != best.score) return s.score > best.score;
        if ((s.path.second == 0) != (best.path.second == 0)) return s.path.second == 0;
        return s.path.first == best.path.first ? s.path.second < best.path.second : s.path.first < best.path.first;
    }

    function discover(uint256 budget) external {
        (address pol,, address igra, address zeal,,,,,,,,,,,) = manager.protocolConfig();
        require(msg.sender == pol && budget <= 10);
        selected = false;
        // Share one aggregate budget across unsuccessful token pages.
        uint256 probes;
        Basket memory b;
        Bridges memory seen;
        for (uint256 turn; turn < 10 && probes + 2 <= budget && gasleft() >= 550000; ++turn) {
            (bytes32 key, uint256 count) = manager.neighbor(address(manager), nextAsset);
            if (count == 0) return;
            if (nextAsset == 0) endAsset = uint128(count);
            nextAsset = (nextAsset + 1) % endAsset;
            address token = address(uint160(uint256(key)));
            uint256 ticks = manager.availableIncome(token);
            if (ticks >= PoolMath.D) {
                if (b.market.anchor == 0) b = basket(pol, igra, zeal, false);
                if (b.market.bridge == 0) return;
                probes += scan(token, ticks, b, budget - probes, seen);
                if (selected) return;
            }
            if (nextAsset == 0) return;
        }
    }

    function scan(address token, uint256 ticks, Basket memory b, uint256 budget, Bridges memory seen) private returns (uint256 probes) {
        Cursor memory pos = pages[token];
        Sale memory best;
        uint256 start = pos.first;
        do {
            (bytes32 id, uint256 n) = manager.neighbor(token, pos.first);
            if (pos.first == 0 && pos.second == 0) pos.endFirst = uint64(n);
            Leg memory a = probe(id, token);
            ++probes;
            Path memory path = Path(token, id, 0, 0, 0);
            if (a.price != 0 && indexOf(b.market, a.hop.assetOut) != 3) {
                Leg memory empty;
                Sale memory direct = evaluateSale(b, path, a, empty, ticks, false);
                if (wins(direct, best)) best = direct;
            }
            if (a.price != 0 && (indexOf(b.market, a.hop.assetOut) == 3 || best.inventory == 0)) {
                while (true) {
                    (bytes32 other, uint256 length) = manager.neighbor(a.hop.assetOut, pos.second);
                    if (pos.second == 0) pos.endSecond = uint64(length);
                    if (other != id) {
                        if (probes == budget || gasleft() < 390000) {
                            pages[token] = pos;
                            finishPage(token, pos, probes, best);
                            return probes;
                        }
                        path.second = other;
                        (Leg memory c, uint256 reads) = bridgeLeg(seen, other, a.hop.assetOut);
                        probes += reads;
                        Sale memory s = evaluateSale(b, path, a, c, ticks, false);
                        if (wins(s, best)) best = s;
                    }
                    if (++pos.second == pos.endSecond) break;
                }
            }
            pos.second = 0;
            pos.first = (pos.first + 1) % pos.endFirst;
        } while (pos.first != 0 && pos.first != start && probes < budget && gasleft() >= 390000);
        pages[token] = pos;
        finishPage(token, pos, probes, best);
    }

    function finishPage(address token, Cursor memory pos, uint256 probes, Sale memory best) private {
        if (best.inventory != 0) {
            for (uint256 i; i < 7; i++) {
                if (cache[i].token == token) delete cache[i];
            }
            head = (head + 1) % 7;
            cache[head] = best.path;
            selected = true;
        }
        emit Page(token, nextAsset, pos.first, pos.second, probes, best.path.first);
    }

    function reprice(uint256 budget) external view returns (WorkData.Request memory job, uint256 lower) {
        if (!selected || budget > 10 || budget < 2) return (job, 0);
        (address pol,, address igra, address zeal,,,,,,,,,,,) = manager.protocolConfig();
        // A native sale without IGRA inventory needs no B quote. Exclude other endpoints in this case.
        Path memory tip = cache[head];
        Leg memory primary = probe(tip.first, tip.token);
        Bridges memory seen;
        Leg memory secondary;
        if (tip.second != 0) (secondary,) = bridgeLeg(seen, tip.second, primary.hop.assetOut);
        bool nativeOnly = (tip.second == 0 ? primary.hop.assetOut : secondary.hop.assetOut) == address(0);
        Basket memory b = basket(pol, igra, zeal, nativeOnly);
        lower = b.core;
        if (b.market.anchor == 0 || (b.market.bridge == 0 && (!nativeOnly || b.balance[1] != 0))) return (job, lower);
        Sale memory winner;

        uint256 opening;
        for (uint256 i; i < 7; i++) {
            Path memory p = i == 0 ? tip : cache[(head + 7 - i) % 7];
            if (p.token == address(0)) continue;
            if (budget == 0 || (i > 0 && gasleft() < (tip.second == 0 ? 540000 : 920000))) break;
            --budget;
            Leg memory a = i == 0 ? primary : probe(p.first, p.token);
            Leg memory c;
            if (p.second != 0) {
                if (i == 0) {
                    c = secondary;
                    --budget;
                } else {
                    if (budget == 0) break;
                    uint256 reads;
                    (c, reads) = bridgeLeg(seen, p.second, a.hop.assetOut);
                    budget -= reads;
                }
            }
            if (a.hop.epoch != p.epoch1 || c.hop.epoch != p.epoch2) continue;
            uint256 ticks = manager.availableIncome(p.token);
            Sale memory s = evaluateSale(b, p, a, c, ticks, true);
            lower += s.inventory;
            if (i == 0) {
                winner = s;

                opening = ticks;
            }
            if (lower >= 2000 ether) break;
        }
        if (lower >= 2000 ether && winner.inventory != 0) {
            b.core = lower - winner.inventory;
            winner = evaluateSale(b, winner.path, primary, secondary, opening, false);
        }
        if (lower >= 2000 ether && winner.score > 0 && WorkCost.affordable(WorkCost.forecast(), winner.job.useful)) {
            job = winner.job;
        }
    }

    function validate(Hints calldata hints) external view {
        if (msg.data.length > 4096 || hints.assets.length > 10 || hints.routes.length > 2) {
            revert ILog.InvalidWitness();
        }
        (,, address igra, address zeal,,,,,,,,,,,) = manager.protocolConfig();
        address previous;
        for (uint256 i; i < hints.assets.length; ++i) {
            address x = hints.assets[i];
            if (x <= previous || x == zeal || x == igra) revert ILog.InvalidWitness();
            previous = x;
        }
        for (uint256 i; i < hints.routes.length; ++i) {
            Hop[] calldata path = hints.routes[i];
            if (path.length == 0 || path.length > 2 || path[0].assetIn == path[path.length - 1].assetOut) {
                revert ILog.InvalidRoute();
            }
            for (uint256 j; j < path.length; ++j) {
                Hop calldata h = path[j];
                if (h.assetIn == h.assetOut || h.epoch == 0 || (j != 0 && path[j - 1].assetOut != h.assetIn)) {
                    revert ILog.InvalidRoute();
                }
                if (i > 0 && j == 0 && keccak256(abi.encode(path)) == keccak256(abi.encode(hints.routes[0]))) {
                    revert ILog.InvalidRoute();
                }
                if (manager.poolAddress(manager.poolId(h.assetIn, h.assetOut, h.feeBps)) == address(0)) {
                    revert ILog.InvalidRoute();
                }
            }
        }
    }
}
