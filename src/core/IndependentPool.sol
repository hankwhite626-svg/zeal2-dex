// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {
    IIndependentPool,
    IPoolManager,
    Key,
    Seed,
    Add,
    Exit,
    HopOrder,
    Hop,
    Pool,
    LocalAccount,
    Sample,
    Outcome
} from "../interfaces/ZEAL2Interfaces.sol";
import {PoolMath as P} from "../libraries/PoolMath.sol";
import {Delivery} from "../libraries/Delivery.sol";
import {History} from "../libraries/History.sol";

contract IndependentPool is IIndependentPool {
    using History for History.Ring;
    uint256 private constant D = 250000;
    address private immutable manager;
    bytes32 private immutable id;
    bool private immutable isCorePool;
    Pool private state;
    mapping(address => uint128) private ordinary;
    uint256[2] private current;
    uint256[2] private prior;
    uint256 private sequence;
    History.Ring private ring;
    bool private transient busy;

    constructor(Key memory key, bool isCore) {
        if (key.asset0 >= key.asset1 || (isCore && key.feeBps != 50)) revert InvalidKey();
        P.checkFee(key.feeBps);
        state.key = key;
        id = keccak256(abi.encode(key));
        manager = msg.sender;
        isCorePool = isCore;
    }

    modifier idle() {
        if (busy) revert BadPhase();
        _;
    }
    modifier managed() {
        if (msg.sender != manager) revert Denied();
        _;
    }

    function asset(uint256 i) private view returns (address) {
        return i == 0 ? state.key.asset0 : state.key.asset1;
    }

    function total(uint256 i) private view returns (uint256) {
        return uint256(state.reserves[i]) + current[i] + prior[i];
    }

    function tag(uint256 i) private view returns (uint32) {
        return uint32(total(i) % D);
    }

    function live(uint64 epoch) private view {
        if (state.status != 1 || epoch != state.epoch) revert StaleEpoch(id);
    }

    function account(address owner) external view idle returns (LocalAccount memory) {
        return LocalAccount(state, ordinary[owner], current, prior, [tag(0), tag(1)]);
    }

    // The ring is chronological within its epoch. Only the boundary needs both full sums.
    // Share the exact same active epoch, key and chronology checks as the core feed.
    function legWindow(bytes32 expected, address input)
        external
        view
        returns (Hop memory hop, uint128[2] memory reserves, Sample memory cursor, Sample memory first, uint64 latest)
    {
        (, cursor, first, latest) = coreWindow(expected);
        uint256 i = input == asset(0) ? 0 : 1;
        if (input != asset(i)) revert InvalidKey();
        hop = Hop(input, asset(1 - i), state.key.feeBps, state.epoch);
        reserves = state.reserves;
    }

    function coreWindow(bytes32 expected)
        public
        view
        idle
        returns (uint128[3] memory info, Sample memory cursor, Sample memory first, uint64 latest)
    {
        if (id != expected || state.status != 1) revert InvalidKey();
        info = [state.reserves[0], state.reserves[1], state.supply];
        cursor = ring.cursor;
        uint256 count = ring.count;
        uint256 base = uint256(ring.next) + History.N - count;
        if (count < 3) return (info, cursor, first, 0);
        if (ring.samples[(base + count - 1) % History.N].time == block.timestamp) --count;
        if (count < 3) return (info, cursor, first, 0);
        uint256 lo;
        uint256 hi = count;
        while (lo < hi) {
            uint256 mid = (lo + hi) / 2;
            if (uint256(ring.samples[(base + mid) % History.N].time) + 1800 <= block.timestamp) lo = mid + 1;
            else hi = mid;
        }
        if (lo == 0 || count - lo < 2) return (info, cursor, first, 0);
        first = ring.samples[(base + lo - 1) % History.N];
        Sample storage last = ring.samples[(base + count - 1) % History.N];
        Sample storage prev = ring.samples[(base + count - 2) % History.N];
        if (
            last.epoch != state.epoch || prev.epoch != state.epoch || prev.time <= first.time || last.time <= prev.time
                || last.time >= block.timestamp
        ) revert InvalidKey();
        latest = last.time;
    }

    function priceHead() external view idle returns (Sample memory cursor, uint32 next, uint32 count, uint32 capacity) {
        return (ring.cursor, ring.next, ring.count, History.N);
    }

    function samplePage(uint64 epoch, uint32 offset, uint32 size)
        external
        view
        idle
        returns (Sample[] memory page, uint32 nextOffset, bool more)
    {
        if (epoch != state.epoch) revert StaleEpoch(id);
        return ring.page(offset, size);
    }

    function begin(bytes32 op, bool direct) private returns (uint256[2] memory surplus) {
        if (busy) revert BadPhase();
        busy = true;
        emit LocalOpen(op, direct);
        for (uint256 i; i < 2; i++) {
            address a = asset(i);
            uint256 actual = Delivery.funds(a, address(this));
            if (a == address(0)) actual -= msg.value;
            uint256 assigned = total(i) / D;
            if (actual < assigned) revert InsufficientBacking(a);
            surplus[i] = actual - assigned;
        }
        if (state.status == 1) ring.accrue(id, state.reserves);
    }

    function finish(bytes32 op, uint256[2] memory surplus) private {
        for (uint256 i; i < 2; i++) {
            address a = asset(i);
            uint256 actual = Delivery.funds(a, address(this));
            uint256 assigned = total(i) / D;
            if (actual < assigned || actual - assigned != surplus[i]) revert TransferMismatch(a);
            emit LocalBacking(a, actual, assigned, tag(i));
        }
        emit PoolState(id, state.epoch, state);
        emit PLLState(id, state.epoch, current, prior);
        emit LocalEnd(op);
        busy = false;
    }

    function fund(bytes32 op, uint256[2] memory paid) private {
        bool native = asset(0) == address(0);
        if (msg.value != (native ? paid[0] : 0)) revert BadPayment();
        if ((!native && paid[0] > 0) || paid[1] > 0) IPoolManager(manager).fundPool(op);
        for (uint256 i; i < 2; i++) {
            if (paid[i] > 0) emit AssetFlow(op, manager, address(this), asset(i), paid[i], 0);
        }
    }

    function pay(bytes32 op, address recipient, uint256 i, uint256 amount) private {
        if (amount == 0) return;
        Delivery.send(asset(i), recipient, amount);
        emit AssetFlow(op, address(this), recipient, asset(i), 0, amount);
    }

    function quoteMint(uint256 x, uint256 y, bool whole) private view returns (P.Mint memory) {
        return P.mint(state.reserves[0], state.reserves[1], state.supply, x, y, whole);
    }

    function issue(address owner, uint8 kind, uint128 m, uint256[2] memory cost) private {
        if (m == 0) revert ZeroShares();
        state.supply += m;
        for (uint256 i; i < 2; i++) {
            if (cost[i] > type(uint128).max - state.reserves[i] || cost[i] > type(uint256).max - total(i)) {
                revert Capacity();
            }
            state.reserves[i] += uint128(cost[i]);
        }
        if (kind == 0) {
            if (owner == address(0) || owner == address(this)) revert Denied();
            ordinary[owner] += m;
            emit PositionChanged(id, state.epoch, owner, ordinary[owner]);
        } else if (kind == 1) {
            state.pol += m;
        } else {
            state.pll += m;
        }
        emit Liquidity(id, state.epoch, owner, kind, true, m, cost);
    }

    function seedLocal(bytes32 op, Seed calldata s, bool core) external payable managed returns (uint128 minted) {
        if (block.timestamp > s.deadline) revert Expired();
        if (keccak256(abi.encode(s.key)) != id || isCorePool != core) revert InvalidKey();
        if (state.status == 1 || s.previousEpoch != state.epoch) revert StaleEpoch(id);
        uint256[2] memory surplus = begin(op, false);
        minted = uint128(P.seed(s.amounts[0], s.amounts[1]));
        if (minted < s.minShares) revert LimitViolation();
        fund(op, s.amounts);
        ++state.epoch;
        state.status = 1;
        issue(isCorePool ? address(0) : s.recipient, isCorePool ? 1 : 0, minted, [s.amounts[0] * D, s.amounts[1] * D]);
        ring.reset(id, state.epoch);
        finish(op, surplus);
    }

    function addLocal(bytes32 op, Add calldata a)
        external
        payable
        managed
        returns (uint128 minted, uint256[2] memory paid)
    {
        if (a.pool != id) revert InvalidKey();
        if (block.timestamp > a.deadline) revert Expired();
        live(a.epoch);
        uint256[2] memory surplus = begin(op, false);
        P.Mint memory m = quoteMint(P.scaled(a.maxima[0]), P.scaled(a.maxima[1]), true);
        if (m.shares == 0) revert ZeroShares();
        minted = uint128(m.shares);
        if (minted < a.minShares) revert LimitViolation();
        uint256[2] memory cost = [m.x, m.y];
        for (uint256 i; i < 2; i++) {
            if (
                a.maxExcessPpm[i] > 1000000
                    || P.excessPpm(cost[i], state.reserves[i], state.supply, minted) > a.maxExcessPpm[i]
            ) revert RoundingExceeded();
            paid[i] = cost[i] / D;
        }
        fund(op, paid);
        issue(a.recipient, 0, minted, cost);
        finish(op, surplus);
    }

    function quoteExit(address owner, uint64 epoch, uint128 shares)
        public
        view
        idle
        returns (uint256[2] memory out, uint256[2] memory toPriorPllTicks, bool closes)
    {
        live(epoch);
        if (shares == 0 || ordinary[owner] < shares) revert ZeroShares();
        closes = shares == state.supply;
        for (uint256 i; i < 2; i++) {
            out[i] = P.payout(state.reserves[i], state.supply, shares);
            if (closes) toPriorPllTicks[i] = state.reserves[i] % D;
        }
    }

    function exitSelf(Exit calldata p) external returns (uint256[2] memory out) {
        if (p.recipient != msg.sender) revert Denied();
        bytes32 op = keccak256(abi.encode(address(this), ++sequence, uint8(6)));
        out = withdraw(op, msg.sender, p, true);
        emit JobResult(op, msg.sender, 6, Outcome.Complete);
    }

    function exitFor(bytes32 op, address owner, Exit calldata p) external managed returns (uint256[2] memory out) {
        return withdraw(op, owner, p, false);
    }

    function withdraw(bytes32 op, address owner, Exit calldata p, bool direct) private returns (uint256[2] memory out) {
        if (p.pool != id) revert InvalidKey();
        if (block.timestamp > p.deadline) revert Expired();
        bool closes;
        (out,, closes) = quoteExit(owner, p.epoch, p.shares);
        if (
            out[0] < p.minima[0] || out[1] < p.minima[1] || (out[0] == 0 && out[1] == 0)
                || (!p.allowOneZero && (out[0] == 0 || out[1] == 0))
        ) revert LimitViolation();
        uint256[2] memory surplus = begin(op, direct);
        ordinary[owner] -= p.shares;
        state.supply -= p.shares;
        for (uint256 i; i < 2; i++) {
            uint32 old = tag(i);
            state.reserves[i] -= uint128(out[i] * D);
            if (closes) {
                prior[i] += current[i] + state.reserves[i];
                current[i] = 0;
                state.reserves[i] = 0;
            }
            if (tag(i) != old) revert BadPayment();
        }
        if (closes) state.status = 2;
        emit PositionChanged(id, state.epoch, owner, ordinary[owner]);
        emit Liquidity(id, state.epoch, owner, 0, false, p.shares, [out[0] * D, out[1] * D]);
        for (uint256 i; i < 2; i++) {
            pay(op, p.recipient, i, out[i]);
        }
        finish(op, surplus);
    }

    function swapLocal(bytes32 op, HopOrder calldata order)
        external
        payable
        managed
        returns (uint32 newTag, uint256 feeBase)
    {
        live(order.hop.epoch);
        uint256 i = order.hop.assetIn == asset(0) ? 0 : 1;
        uint256 j = 1 - i;
        uint256 f = state.key.feeBps;
        if (order.hop.assetIn != asset(i) || order.hop.assetOut != asset(j) || order.hop.feeBps != f) {
            revert InvalidRoute();
        }
        if (order.oldTag != tag(i)) revert BadPayment();
        uint256[2] memory surplus = begin(op, false);
        uint256 x = state.reserves[i];
        uint256 y = state.reserves[j];
        uint256 a = order.amountIn;
        uint256 b = order.amountOut;
        if (order.exactOut ? P.exactOut(x, y, b, f) != a : P.exactIn(x, y, a, f) != b) revert LimitViolation();
        P.Fees memory k = P.fees(a, f, order.ui != address(0));
        uint256 next;
        (feeBase, next) = P.feeTag(order.oldTag, k.pol + k.ui);
        uint256[2] memory paid;
        paid[i] = a - feeBase;
        fund(op, paid);
        if (a * D - k.pol - k.ui > type(uint256).max - total(i)) revert Capacity();
        state.reserves[i] = uint128(P.settled(x, a, f));
        state.reserves[j] = uint128(y - b * D);
        current[i] += k.pll;
        if ((x + a * D - 25 * a * f) * (y - b * D) < x * y || uint256(state.reserves[i]) * state.reserves[j] < x * y) {
            revert LimitViolation();
        }
        emit Swap(id, state.epoch, order.payer, asset(i), a, b, order.ui, [k.lp, k.pol, k.pll, k.ui]);
        pair(order.allowPrior);
        newTag = tag(i);
        if (newTag != next) revert BadPayment();
        pay(op, manager, j, b);
        finish(op, surplus);
    }

    function pair(bool allowPrior) private {
        P.Mint memory m =
            quoteMint(current[0] + (allowPrior ? prior[0] : 0), current[1] + (allowPrior ? prior[1] : 0), false);
        if (m.shares == 0) return;
        uint256[2] memory cost = [m.x, m.y];
        for (uint256 i; i < 2; i++) {
            uint256 old = allowPrior ? (prior[i] < cost[i] ? prior[i] : cost[i]) : 0;
            prior[i] -= old;
            current[i] -= cost[i] - old;
        }
        issue(address(0), 2, uint128(m.shares), cost);
    }

    function depositLocal(bytes32 op, uint64 epoch, uint256[2] calldata budgetTicks, uint32[2] calldata oldTags)
        external
        payable
        managed
        returns (uint128 minted, uint256[2] memory debitTicks, uint32[2] memory newTags)
    {
        if (!isCorePool) revert Denied();
        live(epoch);
        uint256[2] memory surplus = begin(op, false);
        P.Mint memory m = quoteMint(budgetTicks[0], budgetTicks[1], false);
        if (m.shares == 0) revert NoProgress();
        minted = uint128(m.shares);
        debitTicks = [m.x, m.y];
        uint256[2] memory paid;
        for (uint256 i; i < 2; i++) {
            if (oldTags[i] != tag(i)) revert BadPayment();
            (uint256 n, uint256 t) = P.depositTag(oldTags[i], debitTicks[i]);
            paid[i] = n;
            newTags[i] = uint32(t);
        }
        fund(op, paid);
        issue(address(0), 1, minted, debitTicks);
        if (newTags[0] != tag(0) || newTags[1] != tag(1)) revert BadPayment();
        finish(op, surplus);
    }
}
