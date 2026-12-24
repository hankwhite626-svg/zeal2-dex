// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {DonationToken} from "./Activation.t.sol";
import {ManagerSetup} from "./Manager.t.sol";
import {PoolManager} from "../src/core/PoolManager.sol";
import {
    WorkData,
    IPoolManager,
    IPOLManager,
    IIndependentPool,
    ILog,
    Outcome,
    Trade,
    Add,
    Exit,
    Seed,
    Hints,
    Hop,
    Key,
    LocalAccount,
    Witness
} from "../src/interfaces/ZEAL2Interfaces.sol";

interface ReserveVm {
    function txGasPrice(uint256) external;
    function chainId(uint256) external;
    function prank(address, address) external;
    function warp(uint256) external;
    function store(address target, bytes32 slot, bytes32 value) external;
}

abstract contract BoundFixture is ManagerSetup {
    IPOLManager pol;
    IIndependentPool ordinary;
    uint256 constant D = 250000;
    // At 100 bps, each input base unit contributes exactly 150 ticks to POL.
    // Round up the input, retaining the sub-wei POL balance in all checks.
    uint256 constant ONE = (1 ether * D + 149) / 150;
    uint256 constant TWO = (2 ether * D + 149) / 150;
    uint256 constant OPEN = (2000 ether * D + 149) / 150;

    function peer(string memory name, address home) internal returns (address result) {
        bytes memory init = bytes.concat(vm.getCode(name), abi.encode(home));
        assembly ("memory-safe") { result := create(0, add(init, 32), mload(init)) }
        require(result.code.length > 0);
    }

    function setUp() public override {
        super.setUp();
        bindings.manager = vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 2);
        bindings.pol = peer("POLManager.sol:POLManager", bindings.manager);
        bindings.oracle = peer("PriceOracle.sol:PriceOracle", bindings.manager);
        bindings.hashes[0] = bindings.pol.codehash;
        bindings.hashes[1] = bindings.oracle.codehash;
        m = PoolManager(payable(deploy(plan, bindings)));
        pol = IPOLManager(bindings.pol);
        vm.deal(address(this), 10000000 ether);
        x.approve(address(m), 900);
        z.mint(address(this), 3000000 ether);
        z.approve(address(m), 3000000 ether);
        launch();
        Seed memory s = seed(100);
        s.amounts = [uint256(1000000 ether), 1000000 ether];
        prepareSeed();
        (bytes32 id,,) = m.seedPool{value: 100 ether + (1000000 ether)}(s, false);
        checkSeed();
        ordinary = IIndependentPool(m.poolAddress(id));
    }

    // Match the R3 zero-income opening by creating a backed 100 iKAS reserve
    // deficit before each fixture seed. The real child must close it exactly.
    function prepareSeed() internal {
        (uint256 f,) = m.gasReserve();
        require(f == 300 ether && m.unbatched(address(0)) == 0);
        ReserveVm(address(vm)).store(address(m), bytes32(uint256(7)), bytes32(uint256(200 ether)));
        vm.deal(address(m), address(m).balance - 100 ether);
    }

    function checkSeed() internal {
        (uint256 f,) = m.gasReserve();
        require(f == 300 ether && m.unbatched(address(0)) == 0);
        // Complete the rotation so time-sensitive legacy cases retain their turn.
        for (uint256 i; i < 7; ++i) pol.processPOL();
    }

    function nativeStock() internal view returns (uint256) {
        (uint256 amount,) = pol.stock(address(0));
        return amount;
    }

    function spend(uint256 amount) internal {
        Trade memory t = trade(100, false, amount, 1);
        t.ui = address(0);
        m.swapExactIn{value: amount}(t);
    }
}

contract BoundPOLTest is BoundFixture {
    function testAutomaticOpeningCutoffAndNoRepeat() external {
        spend(OPEN - 25000 ether);
        spend(20000 ether);
        spend(5000 ether);
        require(nativeStock() == 0 && m.unbatched(address(0)) == OPEN * 150);
        spend(ONE);
        require(nativeStock() == OPEN * 150 && m.unbatched(address(0)) == ONE * 150);
        (uint256 inProcess, uint256 ready) = pol.stock(address(0));
        require(inProcess == OPEN * 150 && ready == 0);
        for (uint256 i; i < 6; ++i) {
            pol.processPOL();
        }
        require(nativeStock() == (OPEN + ONE) * 150 && m.unbatched(address(0)) == 0);
        (uint256 base, uint256 assigned, uint256 extra, bool covered) = m.custody(address(0));
        require(covered && extra == 0 && base * D == assigned && base == 2301 ether + 1);
    }

    function testPublicTriggerAndNoDoubleCommit() external {
        spend(OPEN);
        Hints memory hints;
        vm.prank(address(1234));
        require(pol.processPOLWithHints(hints) == Outcome.Complete);
        require(nativeStock() == OPEN * 150 && m.unbatched(address(0)) == 0);
        require(pol.processPOLWithHints(hints) == Outcome.Deferred);
        require(nativeStock() == OPEN * 150);
        (,,, bool covered) = m.custody(address(0));
        require(covered);
    }

    function testUnsupportedSuggestionCannotVetoOpening() external {
        spend(OPEN);
        Hints memory h;
        h.assets = new address[](1);
        h.assets[0] = address(0xabc);
        require(pol.processPOLWithHints(h) == Outcome.Complete);
        (uint256 native,) = pol.stock(address(0));
        (uint256 other,) = pol.stock(address(0xabc));
        require(native == OPEN * 150 && other == 0);
    }

    function testNoEvidenceAboveMinimumCannotBlockCore() external {
        DonationToken token = new DonationToken();
        // Fund both the initial deposit and the larger swap needed to earn 600 iKAS-equivalent tokens.
        token.mint(address(this), 2000000 ether);
        token.approve(address(m), type(uint256).max);
        Seed memory s = seed(100);
        s.key = Key(address(0), address(token), 100);
        s.amounts = [uint256(1000000 ether), 1000000 ether];
        prepareSeed();
        m.seedPool{value: 100 ether + (1000000 ether)}(s, false);
        checkSeed();
        Trade memory t = trade(100, true, 1000000 ether, 1);
        t.hop.assetIn = address(token);
        t.ui = address(0);
        lowerReserve(200 ether);
        m.swapExactIn(t);
        Hints memory hints;
        hints.assets = new address[](1);
        hints.assets[0] = address(token);
        (uint256 eligible, bool open,) = pol.preview(hints);
        require(eligible == 0 && !open);
        for (uint256 i; i < 6; ++i) {
            pol.processPOLWithHints(hints);
        }
        require(m.unbatched(address(token)) == 600 ether * D);
        (uint256 f,) = m.gasReserve();
        require(f == 100 ether);
        spend(TWO);
        pol.processPOLWithHints(hints);
        (f,) = m.gasReserve();
        require(f == 102 ether);
        (uint256 actual, uint256 assigned,, bool covered) = m.custody(address(token));
        require(covered && actual == 600 ether && assigned == m.unbatched(address(token)));
    }

    function testNoDirectAuthority() external {
        WorkData.Request memory job;
        expect(ILog.InvalidWitness.selector);
        m.settle(bytes32(uint256(1)), 0, job);
        vm.prank(address(pol));
        expect(ILog.InvalidWitness.selector);
        m.settle(bytes32(uint256(1)), 0, job);
        Witness memory w;
        expect(ILog.Denied.selector);
        pol.runBounded(w);
        expect(ILog.Denied.selector);
        pol.advance(w, 0, 0, 0);
        expect(ILog.Denied.selector);
        m.startPublic(address(this), bytes32(uint256(1)));
        vm.prank(address(pol));
        expect(ILog.InvalidWitness.selector);
        m.commitIncome(bytes32(uint256(1)), [uint256(1), 0, 0]);
        vm.prank(address(pol));
        expect(ILog.InvalidWitness.selector);
        m.refill(bytes32(uint256(1)), 0);
    }

    // Isolated precondition only. No actual gas credit or claim is simulated as successful.
    function lowerReserve(uint256 amount) private {
        ReserveVm(address(vm)).store(address(m), bytes32(uint256(7)), bytes32(300 ether - amount));
        vm.deal(address(m), address(m).balance - amount);
        (uint256 free,) = m.gasReserve();
        require(free == 300 ether - amount);
    }

    function testDirectRefillCutoffAndInclusiveThreshold() external {
        lowerReserve(1 ether);
        spend(TWO);
        (uint256 free,) = m.gasReserve();
        require(free == 299 ether && m.unbatched(address(0)) == TWO * 150);
        require(pol.processPOL() == Outcome.Complete);
        (uint256 afterRefill,) = m.gasReserve();
        require(afterRefill == 300 ether && m.unbatched(address(0)) == TWO * 150 - 1 ether * D);
        require(nativeStock() == 0);
        lowerReserve(1 ether - 1);
        pol.processPOL();
        require(m.unbatched(address(0)) == TWO * 150 - 1 ether * D);
    }

    function testUnpaidWorkSurvivesPriceGateAndEmptyReserve() external {
        ReserveVm(address(vm)).txGasPrice(1101 gwei);
        lowerReserve(300 ether);
        spend(500000 ether);
        spend(OPEN);
        (uint256 free,) = m.gasReserve();
        require(free == 300 ether);
        for (uint256 i; i < 6; ++i) {
            pol.processPOL();
        }
        require(nativeStock() == OPEN * 150 && m.unbatched(address(0)) == 0);
        (free,) = m.gasReserve();
        require(free == 300 ether);
    }

    function testDepletedReserveLowVolumeRecovery() external {
        lowerReserve(300 ether);
        for (uint256 i = 1; i <= 300; ++i) {
            spend(ONE);
            pol.processPOL();
            (uint256 free,) = m.gasReserve();
            require(free == i * 1 ether);
            (uint256 base, uint256 assigned, uint256 extra, bool ok) = m.custody(address(0));
            require(ok && assigned == base * D && extra == 0 && nativeStock() == 0);
        }
    }

    function testProcessingRefillAndNoDoubleDebit() external {
        spend(OPEN);
        pol.processPOL();
        pol.processPOL();
        lowerReserve(20 ether);
        require(pol.processPOL() == Outcome.Complete);
        (uint256 free,) = m.gasReserve();
        (uint256 remaining, uint256 ready) = pol.stock(address(0));
        require(free == 300 ether && remaining == OPEN * 150 - 20 ether * D && ready == 0);
        pol.processPOL();
        require(nativeStock() == remaining);
        (uint256 actual, uint256 assigned, uint256 surplus, bool ok) = m.custody(address(0));
        require(ok && actual * D == assigned && surplus == 0);
    }

    function testBoundWorkSurvivesCreationDataLoss() external {
        vm.etch(vm.computeCreateAddress(address(m), 1), "");
        spend(OPEN);
        require(pol.processPOL() == Outcome.Complete);
        (uint256 ticks,) = pol.stock(address(0));
        require(ticks == OPEN * 150);
    }

    function testPermanentPeerLoss() external {
        loss(address(pol));
    }

    function testPermanentOracleLoss() external {
        loss(bindings.oracle);
    }

    function loss(address target) private {
        spend(OPEN);
        pol.processPOL();
        pol.processPOL();
        require(nativeStock() == OPEN * 150);
        vm.etch(target, "");
        bytes32 id = m.poolId(address(0), address(z), 100);
        Add memory add =
            Add(id, 1, [uint256(1000 ether), 1000 ether], 1, [uint32(1000000), 1000000], address(this), END);
        (uint128 minted,) = m.addLiquidity{value: 1000 ether}(add);
        spend(ONE);
        require(m.unbatched(address(0)) == ONE * 150);
        Trade memory t = trade(100, true, 1 ether, 100 ether);
        m.swapExactOut(t);
        Exit memory e = Exit(id, 1, minted, [uint256(1), 1], false, address(this), END);
        m.removeLiquidity(e);
        e.shares = ordinary.account(address(this)).ordinary;
        uint256[2] memory paid = ordinary.exitSelf(e);
        require(paid[0] > 0 && paid[1] > 0 && ordinary.account(address(this)).ordinary == 0);
        (,,, bool ok) = m.custody(address(0));
        require(ok && target.code.length == 0);
        (,,, ok) = m.custody(address(z));
        require(ok);
    }

    function grow(uint256 n) private {
        Add memory p = Add(a, 1, [n, 4 * n], 1, [uint32(0), 0], address(this), END);
        m.addLiquidity{value: n}(p);
        p.pool = b;
        p.maxima = address(x) < address(z) ? [9 * n, 16 * n] : [16 * n, 9 * n];
        m.addLiquidity(p);
    }

    function testWarmJointAllocationFromThreeActualFeeStreams() external {
        threeStreams(1);
    }

    function testPairBelowConversionGateAndRespectCutoff() external {
        threeStreams(2);
    }

    function threeStreams(uint256 divisor) private {
        x.mint(address(this), 4000000 ether);
        z.mint(address(this), 8000000 ether);
        x.approve(address(m), type(uint256).max);
        z.approve(address(m), type(uint256).max);
        ReserveVm clock = ReserveVm(address(vm));
        clock.warp(10000);
        grow(20000 ether);
        clock.warp(10600);
        grow(1);
        clock.warp(10900);
        grow(1);
        clock.warp(11800);
        grow(1);
        Seed memory s = seed(100);
        s.key = address(x) < address(z) ? Key(address(x), address(z), 100) : Key(address(z), address(x), 100);
        s.amounts = [uint256(1000000 ether), 1000000 ether];
        prepareSeed();
        m.seedPool{value: 100 ether}(s, false);
        checkSeed();
        Trade memory t = trade(100, true, 5335000 ether / divisor, 1);
        t.ui = address(0);
        m.swapExactIn(t);
        t.hop = Hop(address(x), address(z), 100, 1);
        t.specified = 1600000 ether / divisor;
        m.swapExactIn(t);
        spend(1670000 ether / divisor);
        require(pol.reserved()[0] == 0);
        require(m.unbatched(address(0)) == 1002 ether * D / divisor);
        for (uint256 i; i < 20; ++i) {
            pol.processPOL();
        }
        uint256[4] memory l = pol.reserved();
        require(l[0] > 0 && l[1] > 0 && l[2] > 0 && l[3] > 0, "missing joint assignment");
        require(
            l[1] >= 4 * l[0] && l[1] - 4 * l[0] < 4 && l[3] == l[1] && 9 * l[3] + 9 >= 16 * l[2]
                && 16 * l[2] + 16 >= 9 * l[3]
        );
        address[3] memory assets = [address(0), address(x), address(z)];
        uint256[3] memory assigned = [l[0], l[2], l[1] + l[3]];
        uint256[3] memory expected = [uint256(1002 ether) * D, 960 ether * D, 3201 ether * D];
        for (uint256 i; i < 3; ++i) {
            (uint256 processing, uint256 ready) = pol.stock(assets[i]);
            require(processing + ready + assigned[i] + m.unbatched(assets[i]) == expected[i] / divisor);
            (,,, bool ok) = m.custody(assets[i]);
            require(ok);
        }
    }

    function testIneligiblePublicCallersPreserveMatureLocks() external {
        threeStreams(1);
        ReserveVm clock = ReserveVm(address(vm));
        clock.warp(11801);
        bytes32 locks = keccak256(abi.encode(pol.reserved()));
        address caller = address(0xabba);
        for (uint256 i; i < 4; ++i) {
            clock.txGasPrice(i == 1 ? 0 : i == 2 ? 1101 gwei : 1 gwei);
            if (i == 3) clock.chainId(42);
            for (uint256 j; j < 6; ++j) {
                if (i != 0) clock.prank(caller, caller);
                pol.processPOL();
            }
            require(locks == keccak256(abi.encode(pol.reserved())));
            (uint256 free,) = m.gasReserve();
            require(free == 300 ether);
        }
    }

    function testReadyRefillPreservesBothReservations() external {
        threeStreams(1);
        bytes32 locked = keccak256(abi.encode(pol.reserved()));
        (, uint256 before) = pol.stock(address(0));
        lowerReserve(20 ether);
        require(pol.processPOL() == Outcome.Complete);
        (, uint256 afterRefill) = pol.stock(address(0));
        require(before == afterRefill + 20 ether * D);
        require(locked == keccak256(abi.encode(pol.reserved())));
        (uint256 free,) = m.gasReserve();
        require(free == 300 ether);
    }

    function testFuzzTenSwapReconciliation(uint48 raw) external {
        uint256 supplied;
        uint256 ui;
        uint256 native = address(this).balance;
        uint256 tokens = z.balanceOf(address(this));
        uint256 received;
        for (uint256 j; j < 10; ++j) {
            uint256 n = uint256(raw) + j + 100;
            Trade memory t = trade(100, false, n, 1);
            if (j % 2 == 0) t.ui = address(0);
            else ui += n * 50;
            supplied += n;
            received += m.swapExactIn{value: n}(t).output;
            require(address(this).balance + supplied == native && z.balanceOf(address(this)) == tokens + received);
            require(m.uiCredit(address(this), address(0)) == ui);
            require(m.unbatched(address(0)) == supplied * 150 && nativeStock() == 0);
            LocalAccount memory l = ordinary.account(address(this));
            require(l.current[0] == supplied * 100 - ui && l.ordinary == 1000000 ether);
            require(l.state.reserves[0] == 1000000 ether * D + supplied * (D - 250));
            require(l.state.reserves[1] == (1000000 ether - received) * D);
            require(address(ordinary).balance + address(m).balance == 1000300 ether + supplied);
            (uint256 base, uint256 ticks, uint256 extra, bool ok) = m.custody(address(0));
            require(ok && ticks == base * D && extra == 0);
            (uint256 free,) = m.gasReserve();
            require(free == 300 ether);
        }
    }

    function testAggregatedOpeningsAndOuterRollback() external {
        spend(OPEN);
        try this.commitThenFail() {
            revert();
        } catch (bytes memory reason) {
            require(keccak256(reason) == keccak256(abi.encodeWithSignature("Error(string)", "undo")));
        }
        require(nativeStock() == 0 && m.unbatched(address(0)) == OPEN * 150);
        require(pol.processPOL() == Outcome.Complete);
        spend(OPEN);
        for (uint256 i; i < 6; ++i) {
            pol.processPOL();
        }
        require(nativeStock() == OPEN * 300 && m.unbatched(address(0)) == 0);
    }

    function commitThenFail() external {
        require(pol.processPOL() == Outcome.Complete && nativeStock() == OPEN * 150);
        revert("undo");
    }
}
