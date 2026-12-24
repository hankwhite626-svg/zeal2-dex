// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkCost} from "../libraries/WorkCost.sol";
import {ILog, Outcome, Key} from "../interfaces/ZEAL2Interfaces.sol";
import {PoolMath as P} from "../libraries/PoolMath.sol";
import {PoolId} from "../libraries/PoolId.sol";
import {Delivery} from "../libraries/Delivery.sol";

abstract contract ManagerAccounting is ILog {
    uint256 internal constant D = 250000;
    mapping(bytes32 => address) internal registry;
    mapping(bytes32 => mapping(address => uint32)) internal tags;
    mapping(address => uint256) internal tagSum;
    mapping(address => uint256) internal uiTotal;
    mapping(address => uint256) internal polTotal;
    mapping(address => uint256) internal income;
    mapping(address => mapping(address => uint256)) internal credits;
    uint256 internal free;

    // The manager key enumerates distinct assets. Other keys enumerate registered pools.
    mapping(address => bytes32[]) internal adjacency;
    mapping(address => bool) internal indexedAsset;
    address internal transient initiatingAsset;
    uint256 internal transient incremental;

    function neighbor(address token, uint256 index) external view returns (bytes32 item, uint256 count) {
        bytes32[] storage list = adjacency[token];
        count = list.length;
        if (index < count) item = list[index];
    }

    function availableIncome(address token) public view returns (uint256) {
        return income[token] - (token == initiatingAsset ? incremental : 0);
    }

    // Keep the transient namespace in Chapter 05 order.
    uint256 internal transient usedUnits;
    uint256 internal transient usedCost;
    uint256 internal transient phase;
    uint256 internal transient routeSeq;
    bytes32 internal transient commitment;
    address internal transient activePool;
    bytes32 internal transient activeOp;
    address internal transient first;
    address internal transient second;
    uint256 internal transient amount0;
    uint256 internal transient amount1;
    uint256 internal transient nativeExpected;
    uint256 internal transient callbackRequired;

    function poolId(address x, address y, uint16 fee) public pure returns (bytes32) {
        return PoolId.id(PoolId.canonical(x, y, fee));
    }

    function poolAddress(bytes32 id) external view returns (address) {
        return registry[id];
    }

    function uiCredit(address owner, address asset) external view returns (uint256 uiTicks) {
        return credits[owner][asset];
    }

    function unbatched(address asset) external view returns (uint256 ticks) {
        return income[asset];
    }

    function gasReserve() external view returns (uint256 freeBase, uint256 targetBase) {
        return (free, WorkCost.TARGET);
    }

    function assigned(address asset) internal view returns (uint256 ticks) {
        ticks = polTotal[asset] + uiTotal[asset] + tagSum[asset];
        if (asset == address(0)) ticks += free * D;
        if (ticks % D != 0) revert BadPayment();
    }

    function custody(address asset)
        public
        view
        returns (uint256 actualBase, uint256 assignedTicks, uint256 surplusBase, bool covered)
    {
        actualBase = Delivery.funds(asset, address(this));
        assignedTicks = assigned(asset);
        covered = actualBase >= assignedTicks / D;
        if (covered) surplusBase = actualBase - assignedTicks / D;
    }

    function surplus(address asset) internal view returns (uint256 extra) {
        (,, uint256 rest, bool ok) = custody(asset);
        if (!ok) revert InsufficientBacking(asset);
        return rest;
    }

    function reconcile(address asset, uint256 beforeExtra) internal {
        (uint256 actual, uint256 ticks, uint256 extra, bool ok) = custody(asset);
        if (!ok || extra != beforeExtra) revert TransferMismatch(asset);
        emit CustodyState(asset, actual, ticks);
    }

    function received(bytes32 op, address from, address asset, uint256 amount) internal {
        emit AssetFlow(op, from, address(this), asset, amount, 0);
    }

    function receivedNative(bytes32 op) internal {
        if (msg.value != 0) received(op, msg.sender, address(0), msg.value);
    }

    function nativeToPool(bytes32 op, address pool, uint256 native) internal {
        if (native != 0) emit AssetFlow(op, address(this), pool, address(0), 0, native);
    }

    function completed(bytes32 op, uint8 kind) internal {
        emit JobResult(op, msg.sender, kind, Outcome.Complete);
    }

    function requireIdle() internal view {
        if (phase != 0 || commitment != 0 || activePool != address(0)) revert BadPhase();
    }

    function enter(uint256 next, uint8 kind) internal returns (bytes32 op) {
        requireIdle();
        phase = next;
        op = keccak256(abi.encode(++routeSeq, kind, bytes32(0)));
        emit GroupOpen(op, kind);
    }

    function updateTag(bytes32 id, address asset, uint32 previous, uint32 next) internal {
        tags[id][asset] = next;
        tagSum[asset] = tagSum[asset] - previous + next;
    }

    function postFee(
        bytes32 id,
        address asset,
        uint256 a,
        uint16 rate,
        address ui,
        uint32 oldTag,
        uint32 newTag,
        uint256 retained
    ) internal {
        if (registry[id] == address(0) || tags[id][asset] != oldTag) revert BadPayment();
        P.Fees memory k = P.fees(a, rate, ui != address(0));
        (uint256 units, uint256 next) = P.feeTag(oldTag, k.pol + k.ui);
        if (units != retained || next != newTag || units > a) revert BadPayment();
        updateTag(id, asset, oldTag, newTag);
        if (phase == 6) {
            initiatingAsset = asset;
            incremental = k.pol;
        }
        if (!indexedAsset[asset]) {
            indexedAsset[asset] = true;
            adjacency[address(this)].push(bytes32(uint256(uint160(asset))));
        }
        if (k.ui > 0) {
            credits[ui][asset] += k.ui;
            uiTotal[asset] += k.ui;
            emit UIState(ui, asset, credits[ui][asset]);
        }
        postIncome(asset, k.pol);
        emit TagChanged(id, asset, oldTag, newTag, retained, false);
    }

    function postIncome(address asset, uint256 ticks) internal {
        income[asset] += ticks;
        polTotal[asset] += ticks;
        emit Income(asset, income[asset]);
    }

    function claimUI(address asset) external returns (uint256 base) {
        bytes32 op = enter(8, 21);
        uint256 extra = surplus(asset);
        uint256 ticks = credits[msg.sender][asset];
        base = ticks / D;
        if (base == 0) revert NoProgress();
        credits[msg.sender][asset] = ticks % D;
        uiTotal[asset] -= base * D;
        emit UIState(msg.sender, asset, ticks % D);
        send(op, asset, msg.sender, base);
        emit Claimed(msg.sender, asset, msg.sender, 0, base);
        reconcile(asset, extra);
        completed(op, 21);
        afterClaim();
    }

    function afterClaim() internal virtual {
        phase = 0;
    }

    function arm(bytes32 op, Key memory k, uint256[2] memory sendBase, uint256 expected) internal {
        address pool = registry[PoolId.id(k)];
        if (pool == address(0) || activePool != address(0) || !allowed()) revert BadPhase();
        activePool = pool;
        activeOp = op;
        first = k.asset0;
        second = k.asset1;
        amount0 = first == address(0) ? 0 : sendBase[0];
        amount1 = sendBase[1];
        nativeExpected = expected;
        callbackRequired = amount0 != 0 || amount1 != 0 ? 1 : 0;
    }

    function allowed() private view returns (bool) {
        uint8 p = uint8(phase);
        return p == 6 || p == 7 || p == 9;
    }

    function fundPool(bytes32 operation) external {
        if (!allowed() || msg.sender != activePool || operation != activeOp || callbackRequired != 1) {
            revert BadPhase();
        }
        callbackRequired = 0;
        send(activeOp, first, activePool, amount0);
        send(activeOp, second, activePool, amount1);
    }

    function send(bytes32 op, address asset, address to, uint256 n) internal {
        if (n == 0) return;
        Delivery.send(asset, to, n);
        emit AssetFlow(op, address(this), to, asset, 0, n);
    }

    receive() external payable {
        if (!allowed() || msg.sender != activePool || msg.value == 0 || msg.value != nativeExpected) {
            revert BadPayment();
        }
        nativeExpected = 0;
        receivedNative(activeOp);
    }

    function disarm() internal {
        if (activePool == address(0) || nativeExpected != 0 || callbackRequired != 0) revert BadPhase();
        activePool = address(0);
        activeOp = 0;
        first = address(0);
        second = address(0);
        amount0 = 0;
        amount1 = 0;
    }
}
