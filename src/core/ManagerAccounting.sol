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
    mapping(address => uint256) internal gasDue;
    uint256 internal totalDue;
    uint256 internal free;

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

    function gasAccount(address payee) external view returns (uint256 freeBase, uint256 dueBase, uint256 targetBase) {
        return (free, gasDue[payee], WorkCost.TARGET);
    }

    function assigned(address asset) internal view returns (uint256 ticks) {
        ticks = polTotal[asset] + uiTotal[asset] + tagSum[asset];
        if (asset == address(0)) ticks += (free + totalDue) * D;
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

    function enter(uint256 next, uint8 kind) internal returns (bytes32 op) {
        if (phase != 0 || commitment != 0 || activePool != address(0)) revert BadPhase();
        phase = next;
        op = keccak256(abi.encode(++routeSeq, kind, bytes32(0)));
        emit GroupOpen(op, kind);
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
        tags[id][asset] = newTag;
        tagSum[asset] = tagSum[asset] - oldTag + newTag;
        income[asset] += k.pol;
        polTotal[asset] += k.pol;
        if (k.ui > 0) {
            credits[ui][asset] += k.ui;
            uiTotal[asset] += k.ui;
            emit UIState(ui, asset, credits[ui][asset]);
        }
        emit Income(asset, income[asset]);
        emit TagChanged(id, asset, oldTag, newTag, retained, false);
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
        deliverClaim(op, asset, base, 0, extra);
    }

    function claimGas() external returns (uint256 base) {
        bytes32 op = enter(8, 22);
        base = gasDue[msg.sender];
        if (base == 0) revert NoProgress();
        uint256 extra = surplus(address(0));
        gasDue[msg.sender] = 0;
        totalDue -= base;
        deliverClaim(op, address(0), base, 1, extra);
    }

    function deliverClaim(bytes32 op, address asset, uint256 base, uint8 kind, uint256 extra) private {
        Delivery.send(asset, msg.sender, base);
        emit AssetFlow(op, address(this), msg.sender, asset, 0, base);
        emit Claimed(msg.sender, asset, msg.sender, kind, base);
        reconcile(asset, extra);
        emit JobResult(op, msg.sender, 21 + kind, Outcome.Complete);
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
        push(first, amount0);
        push(second, amount1);
    }

    function push(address asset, uint256 n) private {
        if (n == 0) return;
        Delivery.send(asset, activePool, n);
        emit AssetFlow(activeOp, address(this), activePool, asset, 0, n);
    }

    receive() external payable {
        if (!allowed() || msg.sender != activePool || msg.value == 0 || msg.value != nativeExpected) {
            revert BadPayment();
        }
        nativeExpected = 0;
        emit AssetFlow(activeOp, msg.sender, address(this), address(0), msg.value, 0);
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
