// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ManagerSetup} from "./Manager.t.sol";
import {ExternalCaller} from "./Composition.t.sol";
import {DonationToken} from "./Activation.t.sol";
import {
    IPoolManager,
    ILog,
    IUser,
    Hop,
    Key,
    Trade,
    Seed,
    Witness,
    Outcome,
    Fill
} from "../src/interfaces/ZEAL2Interfaces.sol";

interface RecordVm {
    struct Log {
        bytes32[] topics;
        bytes data;
        address emitter;
    }
    function recordLogs() external;
    function getRecordedLogs() external returns (Log[] memory);
}

// Only probes the bounded call boundary. No treasury, price or job simulation.
contract WorkObserver {
    uint256 public mode;
    uint256 public calls;
    uint256 public seen;
    bytes32 public digest;
    uint256 public live;
    address public actor;
    uint256 public seq;

    function setMode(uint256 value) external {
        mode = value;
    }

    function runBounded(Witness calldata w) external returns (Outcome) {
        ++calls;
        if (mode == 1) revert();
        if (mode == 2) assembly ("memory-safe") { invalid() }
        if (mode == 3) {
            assembly ("memory-safe") {
                let p := mload(64)
                revert(p, 65536)
            }
        }
        if (mode == 4) {
            assembly ("memory-safe") {
                mstore(0, 255)
                return(0, 32)
            }
        }
        if (mode == 5) {
            assembly ("memory-safe") {
                let p := mload(64)
                return(p, 65536)
            }
        }
        if (mode == 6) return Outcome.Skipped;
        IPoolManager m = IPoolManager(msg.sender);
        seen = w.opening[0];
        live = m.unbatched(address(0));
        actor = w.actor;
        seq = w.routeSeq;
        digest = keccak256(abi.encode(w));
        if (mode == 8) {
            bytes32 ticket = keccak256(
                abi.encode(block.chainid, msg.sender, address(this), uint8(2), w, bytes32("ZEAL2/06/WITNESS/03"))
            );
            (bool ok, bytes memory reason) =
                msg.sender.call(abi.encodeCall(m.commitIncome, (ticket, [w.opening[0], uint256(0), uint256(0)])));
            require(!ok && keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.InvalidWitness.selector)));
            return Outcome.Deferred;
        }
        if (mode == 7) {
            (bool exists,) = msg.sender.call(abi.encodeWithSignature("claimGas()"));
            require(!exists);
            denied(abi.encodeCall(m.claimUI, (address(0))));
            denied(abi.encodeCall(m.fundPool, (bytes32(0))));
            Trade memory t =
                Trade(Hop(w.candidates[2], address(0), 50, 1), 1, 1, address(this), address(0), type(uint64).max);
            denied(abi.encodeCall(m.swapExactIn, (t)));
        }
        return Outcome.Complete;
    }

    function denied(bytes memory data) private {
        (bool ok, bytes memory reason) = msg.sender.call(data);
        require(!ok && keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.BadPhase.selector)));
    }
}

contract AutomationTest is ManagerSetup {
    uint256 constant CREATION = 100 ether * 250000;
    RecordVm constant logs = RecordVm(address(vm));
    WorkObserver observer;

    function setUp() public override {
        super.setUp();
        launch();
        z.mint(address(this), 200000);
        z.approve(address(m), 200000);
        Seed memory s = seed(20);
        s.amounts = [uint256(100000), 100000];
        m.seedPool{value: 100 ether + (100000)}(s, false);
        // Fault injection only. Replace the bound marker after launch.
        vm.etch(bindings.pol, type(WorkObserver).runtimeCode);
        observer = WorkObserver(bindings.pol);
    }

    function result(Outcome expected) private {
        RecordVm.Log[] memory entries = logs.getRecordedLogs();
        uint256 found;
        for (uint256 i; i < entries.length; i++) {
            if (entries[i].emitter == address(m) && entries[i].topics[0] == keccak256("OptionalResult(uint256,uint8)"))
            {
                ++found;
                require(abi.decode(entries[i].data, (Outcome)) == expected);
            }
        }
        require(found == 1);
    }

    function testOpeningCutoffAndContext() external {
        Trade memory t = trade(20, false, 100, 1);
        logs.recordLogs();
        m.swapExactIn{value: 100}(t);
        result(Outcome.Complete);
        require(observer.calls() == 1 && observer.seen() == CREATION + 0 && observer.live() == CREATION + 3000);
        uint256 seq = observer.seq();
        address[3] memory candidates;
        uint256[3] memory empty;
        empty[0] = CREATION;
        candidates[1] = address(x);
        candidates[2] = address(z);
        bytes32 context = keccak256(abi.encodeCall(IUser.swapExactIn, (t)));
        Witness memory w = Witness(seq, context, address(this), candidates, empty);
        require(observer.digest() == keccak256(abi.encode(w)));
        m.swapExactIn{value: 100}(t);
        require(
            observer.calls() == 2 && observer.seen() == CREATION + 3000 && observer.live() == CREATION + 6000 && observer.seq() == seq + 1
        );
        require(m.uiCredit(address(this), address(0)) == 2000);
    }

    function testDistinctNonCoreCandidates() external {
        DonationToken first = new DonationToken();
        DonationToken second = new DonationToken();
        if (address(first) > address(second)) (first, second) = (second, first);
        first.mint(address(this), 1100);
        second.mint(address(this), 1100);
        first.approve(address(m), 1100);
        second.approve(address(m), 1100);
        Seed memory s = seed(20);
        s.key = Key(address(first), address(second), 20);
        m.seedPool{value: 100 ether}(s, false);
        Trade memory t = trade(20, false, 100, 1);
        t.hop = Hop(address(second), address(first), 20, 1);
        m.swapExactIn(t);
        address[3] memory assets;
        uint256[3] memory empty;
        empty[0] = 2 * CREATION;
        assets[1] = address(x);
        assets[2] = address(z);
        bytes32 context = keccak256(abi.encodeCall(IUser.swapExactIn, (t)));
        Witness memory w = Witness(observer.seq(), context, address(this), assets, empty);
        require(keccak256(abi.encode(w)) == observer.digest());
        require(m.unbatched(address(second)) == 3000 && m.unbatched(address(first)) == 0);
    }

    function testRevertExhaustionAndReturnBounds() external {
        for (uint256 i = 1; i <= 6; i++) {
            observer.setMode(i);
            uint256 tokens = z.balanceOf(address(this));
            logs.recordLogs();
            Fill memory f = m.swapExactIn{value: 100}(trade(20, false, 100, 1));
            result(Outcome.Skipped);
            require(f.output > 0 && z.balanceOf(address(this)) == tokens + f.output);
            require(m.unbatched(address(0)) == CREATION + 3000 * i && m.uiCredit(address(this), address(0)) == 1000 * i);
            if (i <= 3) require(observer.calls() == 0);
        }
        observer.setMode(0);
        m.swapExactIn{value: 100}(trade(20, false, 100, 1));
        require(observer.seen() == CREATION + 18000 && observer.live() == CREATION + 21000);
    }

    function testLowParentGasSkipsChild() external {
        logs.recordLogs();
        Fill memory f = m.swapExactIn{value: 100, gas: 510000}(trade(20, false, 100, 1));
        result(Outcome.Skipped);
        require(f.output > 0 && observer.calls() == 0);
    }

    function testReentryAndNoUnverifiedPayment() external {
        observer.setMode(7);
        for (uint256 i; i < 2; i++) {
            logs.recordLogs();
            m.swapExactIn{value: 100}(trade(20, false, 100, 1));
            result(Outcome.Complete);
            require(observer.calls() == i + 1);
        }
        (uint256 free,) = m.gasReserve();
        require(free == 300 ether);
    }

    function testChangedRuntimeCannotDebitWithCorrectTicket() external {
        observer.setMode(8);
        for (uint256 i = 1; i <= 2; ++i) {
            logs.recordLogs();
            m.swapExactIn{value: 100}(trade(20, false, 100, 1));
            result(Outcome.Deferred);
            require(m.unbatched(address(0)) == CREATION + 3000 * i && observer.calls() == i);
        }
    }

    function testOuterRevertIncludesOptionalEffects() external {
        m.seedPool{value: 100 ether + (1000)}(seed(100), false);
        ExternalCaller caller = new ExternalCaller();
        expect(ExternalCaller.AggregateLimit.selector);
        caller.compose{value: 100}(m, z, type(uint256).max);
        require(observer.calls() == 1 && m.unbatched(address(0)) == 2 * CREATION);
        caller.compose{value: 100}(m, z, 1);
        require(observer.calls() == 3 && observer.actor() == address(caller) && observer.seen() == 2 * CREATION + 3000);
        (uint256 free,) = m.gasReserve();
        require(free == 300 ether);
    }

    function testClaimIsolationAndZeroSkip() external {
        for (uint8 mode = 1; mode <= 7; mode++) {
            observer.setMode(0);
            m.swapExactIn{value: 25001}(trade(20, false, 25001, 1));
            uint256 prior = m.uiCredit(address(this), address(0));
            uint256 wallet = address(this).balance;
            observer.setMode(mode);
            logs.recordLogs();
            require(m.claimUI(address(0)) == 1 && address(this).balance == wallet + 1);
            result(mode == 7 ? Outcome.Complete : Outcome.Skipped);
            require(m.uiCredit(address(this), address(0)) == prior - 250000);
            uint256 calls = observer.calls();
            expect(ILog.NoProgress.selector);
            m.claimUI(address(0));
            require(observer.calls() == calls);
        }
    }

    function testClaimLowGas() external {
        m.swapExactIn{value: 25001}(trade(20, false, 25001, 1));
        uint256 calls = observer.calls();
        logs.recordLogs();
        require(m.claimUI{gas: 200000}(address(0)) == 1);
        result(Outcome.Skipped);
        require(observer.calls() == calls && m.uiCredit(address(this), address(0)) == 10);
    }
}
