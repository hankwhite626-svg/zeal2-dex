// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {WorkData} from "../interfaces/ZEAL2Interfaces.sol";
import {WorkCost} from "../libraries/WorkCost.sol";
import {Activation} from "./Activation.sol";
import {PoolId} from "../libraries/PoolId.sol";
import {PoolMath as P} from "../libraries/PoolMath.sol";
import {
    IIndependentPool,
    IUser,
    IPOLManager,
    Witness,
    Key,
    Seed,
    Add,
    Exit,
    Trade,
    Fill,
    Hop,
    HopOrder,
    LocalAccount,
    Outcome
} from "../interfaces/ZEAL2Interfaces.sol";

contract PoolManager is Activation, IUser {
    struct Bindings {
        uint256 chain;
        address manager;
        address pol;
        address oracle;
        // POLManager, PriceOracle, IGRA and ZEAL2 runtime hashes.
        bytes32[4] hashes;
    }
    bytes32 private immutable polHash;
    address private immutable boundPol;
    address private immutable boundOracle;
    bytes32 private immutable runtimeCommitment;
    uint256 private immutable network;
    // Constructor-only identifiers, with no runtime setters.
    bytes32 private coreA;
    bytes32 private coreB;

    constructor(Plan memory plan, Bindings memory peers) Activation(plan) {
        if (peers.chain != block.chainid || peers.manager != address(this)) revert InvalidKey();
        address[5] memory ids = [address(this), peers.pol, peers.oracle, plan.igra, plan.zeal];
        for (uint256 i = 1; i < 5; i++) {
            if (ids[i] == address(0) || ids[i] == creationData || peers.hashes[i - 1] == bytes32(0)) {
                revert InvalidKey();
            }
            for (uint256 j; j < i; j++) {
                if (ids[i] == ids[j]) revert InvalidKey();
            }
        }
        network = peers.chain;
        polHash = peers.hashes[0];
        boundPol = peers.pol;
        boundOracle = peers.oracle;
        runtimeCommitment = keccak256(abi.encode(peers.hashes));
        coreA = poolId(address(0), plan.zeal, 50);
        coreB = poolId(plan.igra, plan.zeal, 50);
    }

    function activate() public payable override {
        if (block.chainid != network) revert InvalidKey();
        address[4] memory ids = [boundPol, boundOracle, igraToken, zealToken];
        bytes32[4] memory hashes;
        for (uint256 i; i < 4; i++) {
            if (ids[i].code.length == 0) revert InvalidKey();
            hashes[i] = ids[i].codehash;
        }
        if (keccak256(abi.encode(hashes)) != runtimeCommitment) revert InvalidKey();
        super.activate();
    }

    function protocolConfig()
        external
        view
        returns (
            address polManager,
            address oracle,
            address igra,
            address zeal2,
            bool active,
            bytes32 a,
            bytes32 b,
            uint256[4] memory seedBase,
            uint256 gasSeed,
            bool enabled,
            uint256 jobUnits,
            uint256 price,
            uint256 txUnits,
            uint256 txCost,
            uint64 lastConversionAt
        )
    {
        return (
            boundPol,
            boundOracle,
            igraToken,
            zealToken,
            activated,
            coreA,
            coreB,
            [a0, a1, b0, b1],
            WorkCost.TARGET,
            WorkCost.priceLimit() != 0,
            CHILD_GAS,
            WorkCost.priceLimit(),
            WorkCost.UNIT_CAP,
            WorkCost.costLimit(),
            conversionClock
        );
    }

    function start(address recipient, uint64 deadline, uint8 kind) private returns (bytes32 op) {
        if (!activated) revert BadPhase();
        op = enter(6, kind);
        if (recipient == address(0) || recipient == address(this)) revert Denied();

        if (block.timestamp > deadline) revert Expired();
    }

    function complete(bytes32 op, uint8 kind) private {
        completed(op, kind);
        phase = 0;
    }

    function opening(address asset) private view returns (uint256) {
        uint256 extra = surplus(asset);
        if (asset != address(0)) return extra;
        if (extra < msg.value) revert InsufficientBacking(asset);
        return extra - msg.value;
    }

    function fundLiquidity(bytes32 op, Key memory k, uint256[2] memory paid, uint256 required)
        private
        returns (uint256[2] memory extra)
    {
        if (msg.value != required) revert BadPayment();
        extra = [opening(k.asset0), opening(k.asset1)];
        receivedNative(op);
        if (k.asset0 != address(0)) collect(op, k.asset0, msg.sender, paid[0]);
        collect(op, k.asset1, msg.sender, paid[1]);
    }

    function reconcilePair(Key memory k, uint256[2] memory extra) private {
        reconcile(k.asset0, extra[0]);
        reconcile(k.asset1, extra[1]);
    }

    function finishLiquidity(
        bytes32 op, Key memory k, uint256 native, uint256[2] memory extra, uint8 kind, uint256 returnToSender
    ) private {
        nativeToPool(op, activePool, native);
        disarm();
        send(op, address(0), msg.sender, returnToSender);
        reconcilePair(k, extra);
        complete(op, kind);
    }

    uint256 private constant POOL_CREATION_FEE = 100 ether;

    function seedPool(Seed calldata s, bool service) external payable returns (bytes32 id, uint64 epoch, uint128 minted) {
        bytes32 op = start(s.recipient, s.deadline, 3);
        id = PoolId.id(s.key);
        if (id == coreA || id == coreB) revert InvalidKey();
        P.checkFee(s.key.feeBps);
        uint256 expected = P.seed(s.amounts[0], s.amounts[1]);
        if (expected < s.minShares) revert LimitViolation();
        bool fresh = registry[id] == address(0);
        uint256 fee = fresh ? POOL_CREATION_FEE : 0;
        uint256 native = s.key.asset0 == address(0) ? s.amounts[0] : 0;
        uint256 prior;
        if (fresh) {
            if (s.previousEpoch != 0) revert StaleEpoch(id);
            if (native == 0) prior = opening(address(0));
            registerPool(s.key, false);
        } else {
            LocalAccount memory l = snapshot(id);
            if (
                l.state.status != 2 || l.state.epoch != s.previousEpoch || l.state.supply != 0
                    || s.previousEpoch == type(uint64).max
            ) revert StaleEpoch(id);
        }
        epoch = s.previousEpoch + 1;
        uint256[2] memory extra = fundLiquidity(op, s.key, s.amounts, native + fee);
        arm(op, s.key, s.amounts, 0);
        minted = IIndependentPool(activePool).seedLocal{value: native}(op, s, false);
        if (minted != expected || snapshot(id).state.epoch != epoch) revert BadPayment();
        uint256 ui;
        if (fresh) {
            if (service) {
                if (msg.sender != tx.origin || msg.sender.code.length != 0 || tx.gasprice == 0) revert Denied();
                ui = 50 ether;
            }
            postIncome(address(0), (fee - ui) * D);
        }
        finishLiquidity(op, s.key, native, extra, 3, ui);
        if (fresh) {
            if (native == 0) reconcile(address(0), prior);
            afterClaim();
        }
    }

    function addLiquidity(Add calldata p) external payable returns (uint128 minted, uint256[2] memory paid) {
        bytes32 op = start(p.recipient, p.deadline, 4);
        LocalAccount memory l = snapshot(p.pool);
        requireActive(l, p.pool, p.epoch);
        Key memory k = l.state.key;
        P.Mint memory m = P.mint(
            l.state.reserves[0], l.state.reserves[1], l.state.supply, P.scaled(p.maxima[0]), P.scaled(p.maxima[1]), true
        );
        if (m.shares == 0) revert ZeroShares();
        uint256[2] memory cost = [m.x / D, m.y / D];
        uint256[2] memory extra = fundLiquidity(op, k, cost, k.asset0 == address(0) ? p.maxima[0] : 0);
        unchanged(p.pool, l);
        uint256 native = k.asset0 == address(0) ? cost[0] : 0;
        arm(op, k, cost, 0);
        (minted, paid) = IIndependentPool(activePool).addLocal{value: native}(op, p);
        if (minted != m.shares || paid[0] != cost[0] || paid[1] != cost[1]) revert BadPayment();
        finishLiquidity(op, k, native, extra, 4, msg.value - native);
    }

    function removeLiquidity(Exit calldata p) external returns (uint256[2] memory received) {
        bytes32 op = start(p.recipient, p.deadline, 5);
        Key memory k = snapshot(p.pool).state.key;
        uint256[2] memory extra = [surplus(k.asset0), surplus(k.asset1)];
        received = IIndependentPool(registry[p.pool]).exitFor(op, msg.sender, p);
        snapshot(p.pool);
        reconcilePair(k, extra);
        complete(op, 5);
    }

    function swapExactIn(Trade calldata t) external payable returns (Fill memory) {
        return tradeDirect(t);
    }

    function swapExactOut(Trade calldata t) external payable returns (Fill memory) {
        return tradeDirect(t);
    }

    function tradeDirect(Trade calldata t) private returns (Fill memory fill) {
        bool exactOut = msg.sig == this.swapExactOut.selector;
        uint8 kind = exactOut ? 2 : 1;
        bytes32 op = start(t.recipient, t.deadline, kind);
        Hop calldata h = t.hop;
        address input = h.assetIn;
        address output = h.assetOut;
        bytes32 id = poolId(input, output, h.feeBps);
        LocalAccount memory l = snapshot(id);
        requireActive(l, id, h.epoch);
        uint256 side = inputSide(l, input);
        uint256 x = l.state.reserves[side];
        uint256 y = l.state.reserves[1 - side];
        fill.input = exactOut ? P.exactOut(x, y, t.specified, h.feeBps) : t.specified;
        fill.output = exactOut ? t.specified : P.exactIn(x, y, t.specified, h.feeBps);
        uint256 beforeIn = opening(input);
        uint256 beforeOut = opening(output);
        Witness memory proof = openingProof(msg.sender, keccak256(msg.data));
        if (exactOut ? fill.input > t.limit : fill.output < t.limit) revert LimitViolation();
        if (input == address(0)) {
            if (msg.value != (exactOut ? t.limit : fill.input)) revert BadPayment();
            receivedNative(op);
            fill.refund = msg.value - fill.input;
        } else {
            if (msg.value != 0) revert BadPayment();
            collect(op, input, msg.sender, fill.input);
        }
        HopOrder memory order = HopOrder(h, fill.input, fill.output, exactOut, msg.sender, t.ui, false, 0);
        unchanged(id, l);
        settleHop(op, order, id, l);
        send(op, output, t.recipient, fill.output);
        send(op, address(0), msg.sender, fill.refund);
        reconcile(input, beforeIn);
        reconcile(output, beforeOut);
        emit RoutePaid(op, msg.sender, t.recipient, input, output, fill.input, fill.output, fill.refund);
        completed(op, kind);
        automatic(proof);
    }

    // Claims and successful first seeds share the post-settlement snapshot.
    function afterClaim() internal override {
        automatic(openingProof(msg.sender, keccak256(msg.data)));
    }

    function automatic(Witness memory proof) private {
        emit OptionalResult(proof.routeSeq, optionalWork(proof, 2));
    }

    function openingProof(address actor, bytes32 context) private view returns (Witness memory w) {
        w.candidates = [address(0), igraToken, zealToken];
        w.opening = [income[address(0)], income[igraToken], income[zealToken]];
        w.context = context;
        w.routeSeq = routeSeq;
        w.actor = actor;
    }

    // The fixed forwarded budget is checked again against a peer-frame gas delta.
    uint256 private constant CHILD_GAS = WorkCost.CHILD;
    uint256 private constant PARENT_RESERVE = 60000;

    function startPublic(address actor, bytes32 context) external returns (Outcome) {
        if (!peer() || !activated || actor == address(0)) {
            revert Denied();
        }
        requireIdle();
        ++routeSeq;
        return optionalWork(openingProof(actor, context), 3);
    }

    function peer() private view returns (bool) {
        return msg.sender == boundPol && msg.sender.codehash == polHash;
    }

    function consume(bytes32 ticket) private {
        uint8 mode = uint8(phase);
        if (
            !peer() || (mode != 2 && mode != 3) || ticket == 0
                || ticket != commitment
        ) revert InvalidWitness();
        commitment = 0;
        phase = (phase & ~uint256(255)) | 5;
    }

    // Only a reclassification. Physical balances and aggregate POL liability stay identical.
    function commitIncome(bytes32 ticket, uint256[3] calldata ticks) external {
        consume(ticket);
        for (uint256 i; i < 3; ++i) {
            uint256 cap;
            assembly ("memory-safe") { cap := tload(add(16, i)) }
            if (ticks[i] > cap) revert InvalidWitness();
            address asset = i == 0 ? address(0) : i == 1 ? igraToken : zealToken;
            income[asset] -= ticks[i];
            if (ticks[i] != 0) emit Income(asset, income[asset]);
        }
    }

    function refill(bytes32 ticket, uint256 processingTicks) external returns (uint256 base) {
        consume(ticket);
        phase += 2; // Checking to restricted settlement, preserving the actor.
        if (free > WorkCost.DIRECT) revert NoProgress();
        uint256 openingNative;
        assembly ("memory-safe") { openingNative := tload(16) }
        base = openingNative / D;
        if (processingTicks != 0) {
            if (base != 0 || processingTicks > polTotal[address(0)] - income[address(0)]) revert InvalidWitness();
            base = processingTicks / D;
        }
        if (base == 0) revert NoProgress();
        if (base > WorkCost.TARGET - free) base = WorkCost.TARGET - free;
        uint256 ticks = base * D;
        if (processingTicks == 0) {
            income[address(0)] -= ticks;
            emit Income(address(0), income[address(0)]);
        }
        polTotal[address(0)] -= ticks;
        free += base;
        emit Refilled(processingTicks != 0, base, free);
    }

    function optionalWork(Witness memory w, uint8 purpose) private returns (Outcome result) {
        if (gasleft() > CHILD_GAS + PARENT_RESERVE) {
            phase = (uint256(uint160(w.actor)) << 8) | purpose;
            commitment = keccak256(
                abi.encode(block.chainid, address(this), boundPol, purpose, w, bytes32("ZEAL2/06/WITNESS/03"))
            );
            uint256[3] memory caps = w.opening;
            assembly ("memory-safe") {
                tstore(16, mload(add(caps, 0)))
                tstore(17, mload(add(caps, 32)))
                tstore(18, mload(add(caps, 64)))
            }
            bytes memory payload = abi.encodeCall(IPOLManager.runBounded, (w));
            address target = boundPol;
            uint256 status;
            // Copy at most one word even when the child reverts with oversized data.
            uint256 budget = CHILD_GAS;
            assembly ("memory-safe") {
                let ok := call(budget, target, 0, add(payload, 32), mload(payload), 0, 32)
                if and(ok, eq(returndatasize(), 32)) { status := mload(0) }
            }
            if (status <= uint256(Outcome.Complete)) result = Outcome(status);
            assembly ("memory-safe") {
                tstore(16, 0)
                tstore(17, 0)
                tstore(18, 0)
            }
            commitment = bytes32(0);
        }
        initiatingAsset = address(0);
        incremental = 0;
        phase = 0;
    }

    uint64 private conversionClock;

    function settle(bytes32 ticket, bytes32 op, WorkData.Request calldata job)
        external
        returns (WorkData.Receipt memory result)
    {
        consume(ticket);
        phase += 2;
        address actor = address(uint160(phase >> 8));
        if (job.kind > 2 || !WorkCost.direct(actor)) revert Denied();
        result = applyWork(op, job, WorkCost.METER, actor, igraToken, zealToken, conversionClock);
        if (job.kind == 2) conversionClock = uint64(block.timestamp);
    }
}
