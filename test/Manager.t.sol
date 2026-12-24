// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PoolManager} from "../src/core/PoolManager.sol";
import {Activation} from "../src/core/Activation.sol";
import {DonationToken} from "./Activation.t.sol";
import {
    IIndependentPool,
    ILog,
    Key,
    Seed,
    Trade,
    Hop,
    Exit,
    Add,
    Fill,
    Sample,
    LocalAccount
} from "../src/interfaces/ZEAL2Interfaces.sol";

interface LaunchVm {
    function getCode(string calldata) external view returns (bytes memory);
    function computeCreateAddress(address, uint256) external pure returns (address);
    function getNonce(address) external view returns (uint64);
    function etch(address, bytes calldata) external;
    function prank(address) external;
    function expectRevert(bytes calldata) external;
    function chainId(uint256) external;
    function deal(address, uint256) external;
}

abstract contract ManagerSetup {
    LaunchVm internal constant vm = LaunchVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    uint256 internal constant PAYMENT = 300 ether + 100;
    uint64 internal constant END = type(uint64).max;
    PoolManager internal m;
    DonationToken internal x;
    DonationToken internal z;
    bytes32 internal a;
    bytes32 internal b;
    address internal data;
    Activation.Plan internal plan;
    PoolManager.Bindings internal bindings;
    receive() external payable {}

    function setUp() public virtual {
        x = new DonationToken();
        z = new DonationToken();
        plan = Activation.Plan(
            address(x), address(z), address(this), address(this), address(this), [uint256(100), 400, 900, 1600]
        );
        uint256 nonce = vm.getNonce(address(this));
        bindings = PoolManager.Bindings(
            block.chainid,
            vm.computeCreateAddress(address(this), nonce),
            vm.computeCreateAddress(address(this), nonce + 1),
            vm.computeCreateAddress(address(this), nonce + 2),
            [keccak256(hex"600200"), keccak256(hex"600300"), address(x).codehash, address(z).codehash]
        );
        m = PoolManager(payable(deploy(plan, bindings)));
        require(address(m) == bindings.manager);
        data = vm.computeCreateAddress(address(m), 1);
        require(data.codehash == keccak256(bytes.concat(hex"00", vm.getCode("IndependentPool.sol:IndependentPool"))));
        // Distinct code markers represent the two future identities, without implementing any method.
        require(marker(hex"600200") == bindings.pol);
        require(marker(hex"600300") == bindings.oracle);
        a = m.poolId(address(0), address(z), 50);
        b = m.poolId(address(z), address(x), 50);
        x.mint(address(this), 900);
        z.mint(address(this), 2000);
        z.approve(address(m), 2000);
        x.approve(address(m), 900);
    }

    function marker(bytes3 runtime) private returns (address result) {
        bytes memory init = abi.encodePacked(hex"62", runtime, hex"6000526003601df3");
        assembly ("memory-safe") { result := create(0, add(init, 32), mload(init)) }
    }

    function deploy(Activation.Plan memory p, PoolManager.Bindings memory peers) internal returns (address result) {
        bytes memory init = bytes.concat(vm.getCode("PoolManager.sol:PoolManager"), abi.encode(p, peers));
        require(init.length <= 49152);
        assembly ("memory-safe") { result := create(0, add(init, 32), mload(init)) }
        if (result == address(0)) {
            bytes memory reason;
            assembly ("memory-safe") {
                reason := mload(64)
                mstore(reason, returndatasize())
                returndatacopy(add(reason, 32), 0, returndatasize())
                mstore(64, add(reason, 64))
            }
            require(keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.InvalidKey.selector)));
        }
    }

    function seed(uint16 fee) internal view returns (Seed memory) {
        return Seed(Key(address(0), address(z), fee), 0, [uint256(1000), 1000], 1000, address(this), END);
    }

    function trade(uint16 fee, bool reverse, uint256 specified, uint256 limit) internal view returns (Trade memory t) {
        Hop memory h = Hop(reverse ? address(z) : address(0), reverse ? address(0) : address(z), fee, 1);
        t = Trade(h, specified, limit, address(this), address(this), END);
    }

    function config(bool active) internal view {
        (bool ok, bytes memory result) = address(m).staticcall(abi.encodeCall(m.protocolConfig, ()));
        bytes memory expected = abi.encode(
            bindings.pol, bindings.oracle, x, z, active, a, b, plan.amounts, 300 ether, block.chainid == 31337 || block.chainid == 38836, uint256(2500000), block.chainid == 31337 ? uint256(1100 gwei) : block.chainid == 38836 ? 2000 gwei : 0, uint256(700000), block.chainid == 31337 ? uint256(0.7 ether) : block.chainid == 38836 ? 1.4 ether : 0, uint64(0)
        );
        require(ok && result.length == 18 * 32 && keccak256(result) == keccak256(expected));
    }

    function untouched() internal view {
        config(false);
        require(m.poolAddress(a) == address(0) && m.poolAddress(b) == address(0));
        require(x.balanceOf(address(this)) == 900 && z.balanceOf(address(this)) == 2000);
        require(address(m).balance == 0 && x.balanceOf(address(m)) == 0 && z.balanceOf(address(m)) == 0);
        require(vm.getNonce(address(m)) == 2);
        require(
            vm.computeCreateAddress(address(m), 2).code.length == 0
                && vm.computeCreateAddress(address(m), 3).code.length == 0
        );
        (uint256 free,) = m.gasReserve();
        require(free == 0);
    }

    function expect(bytes4 selector) internal {
        vm.expectRevert(abi.encodeWithSelector(selector));
    }

    function launch() internal {
        m.activate{value: PAYMENT}();
    }
}

contract LaunchTest is ManagerSetup {
    function testWrongNetworkAndNonce() external {
        require(deploy(plan, bindings) == address(0));
        bindings.manager = vm.computeCreateAddress(address(this), vm.getNonce(address(this)));
        bindings.chain++;
        require(deploy(plan, bindings) == address(0));
        vm.chainId(block.chainid + 1);
        expect(ILog.InvalidKey.selector);
        launch();
        untouched();
    }

    function testBadBinding() external {
        bindings.manager = vm.computeCreateAddress(address(this), vm.getNonce(address(this)));
        address original = bindings.oracle;
        bindings.oracle = bindings.pol;
        require(deploy(plan, bindings) == address(0));
        bindings.oracle = original;
        vm.etch(bindings.oracle, hex"600100");
        expect(ILog.InvalidKey.selector);
        launch();
        vm.etch(bindings.oracle, hex"");
        expect(ILog.InvalidKey.selector);
        launch();

        vm.etch(bindings.oracle, hex"600300");
        vm.etch(address(x), hex"600400");
        expect(ILog.InvalidKey.selector);
        launch();
    }

    function testMissingPeer() external {
        vm.etch(bindings.pol, hex"");
        expect(ILog.InvalidKey.selector);
        launch();
        untouched();
    }

    function testBeforeActivation() external {
        expect(ILog.BadPhase.selector);
        m.seedPool{value: 100 ether + (1000)}(seed(100), false);
        expect(ILog.BadPhase.selector);
        m.swapExactIn{value: 100}(trade(50, false, 100, 1));
        untouched();
    }

    function testDonorAndAmount() external {
        address stranger = address(0x8111);
        vm.deal(stranger, PAYMENT);
        expect(ILog.Denied.selector);
        vm.prank(stranger);
        launch();
        expect(ILog.BadPayment.selector);
        m.activate{value: PAYMENT - 200 ether}();
        expect(ILog.BadPayment.selector);
        m.activate{value: PAYMENT - 1}();
        expect(ILog.BadPayment.selector);
        m.activate{value: PAYMENT + 1}();
        untouched();
    }

    function testCombinedAllowance() external {
        z.approve(address(m), 1999);
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(z)));
        launch();
        untouched();
        x.approve(address(m), 0);
        z.approve(address(m), 2000);
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(x)));
        launch();
        untouched();
        require(z.allowance(address(this), address(m)) == 2000);
    }

    function testLateFailureThenRetry() external {
        x.refuse(true);
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(x)));
        launch();
        untouched();
        require(z.allowance(address(this), address(m)) == 2000 && x.allowance(address(this), address(m)) == 900);
        x.refuse(false);
        launch();
        checkLaunch();
    }

    function checkLaunch() private view {
        config(true);
        for (uint256 i; i < 2; i++) {
            bytes32 id = i == 0 ? a : b;
            IIndependentPool pool = IIndependentPool(m.poolAddress(id));
            require(address(pool) == vm.computeCreateAddress(address(m), 2 + i));
            LocalAccount memory l = pool.account(address(this));
            require(l.state.status == 1 && l.state.epoch == 1 && l.state.key.feeBps == 50);
            require(
                l.ordinary == 0 && l.state.pll == 0 && l.state.pol == (i == 0 ? 200 : 1200)
                    && l.state.supply == l.state.pol
            );
            uint256 first = i == 0 ? 100 : (address(x) < address(z) ? 900 : 1600);
            uint256 second = i == 0 ? 400 : (address(x) < address(z) ? 1600 : 900);
            require(l.state.reserves[0] == first * 250000 && l.state.reserves[1] == second * 250000);
            for (uint256 j; j < 2; j++) {
                require(l.current[j] == 0 && l.prior[j] == 0 && l.tags[j] == 0);
            }
            (Sample memory s, uint32 next, uint32 count, uint32 capacity) = pool.priceHead();
            require(s.epoch == 1 && s.time == block.timestamp && next == 1 && count == 1 && capacity == 32);
            require(s.high[0] == 0 && s.high[1] == 0 && s.low[0] == 0 && s.low[1] == 0);
        }
        require(m.poolAddress(a).balance == 100 && z.balanceOf(m.poolAddress(a)) == 400);
        require(x.balanceOf(m.poolAddress(b)) == 900 && z.balanceOf(m.poolAddress(b)) == 1600);
        (uint256 free, uint256 target) = m.gasReserve();
        require(free == 300 ether && target == free);
        address[3] memory assets = [address(0), address(x), address(z)];
        for (uint256 i; i < 3; i++) {
            (uint256 actual, uint256 ticks, uint256 extra, bool covered) = m.custody(assets[i]);
            require(covered && ticks == uint256(250000) * (i == 0 ? 300 ether : 0) && actual == ticks / 250000 + extra);
            require(m.unbatched(assets[i]) == 0 && m.uiCredit(address(this), assets[i]) == 0);
        }
    }

    function testActivationAndReservedKeys() external {
        z.mint(address(m), 77);
        vm.deal(address(m), 12);
        launch();
        checkLaunch();
        require(z.balanceOf(address(m)) == 77 && address(m).balance == 300 ether + 12);
        expect(ILog.Denied.selector);
        launch();
        Seed memory s = seed(50);
        expect(ILog.InvalidKey.selector);
        m.seedPool{value: 100 ether + (1000)}(s, false);
        s.key = IIndependentPool(m.poolAddress(b)).account(address(0)).state.key;
        expect(ILog.InvalidKey.selector);
        m.seedPool{value: 100 ether}(s, false);
        checkLaunch();
    }
}

contract SettlementTest is ManagerSetup {
    bytes32 internal id;
    IIndependentPool internal pool;

    function setUp() public override {
        super.setUp();
        launch();
        z.mint(address(this), 1000000);
        z.approve(address(m), 1000000);
        (id,,) = m.seedPool{value: 100 ether + (1000)}(seed(20), false);
        pool = IIndependentPool(m.poolAddress(id));
    }

    function testRetiredCallsRejected() external {
        bytes4[7] memory removed =
            [bytes4(0x2fcf8448), 0xb70e36f0, 0xed2a2d64, 0xb58c1414, 0xbe04e54f, 0x30b24995, 0x954bd4f8];
        for (uint256 i; i < removed.length; ++i) {
            (bool ok,) = address(m).call(abi.encodePacked(removed[i], new bytes(512)));
            require(!ok);
        }
    }

    function testNoThirdPartyTokenSpend() external {
        uint256 before = z.balanceOf(address(this));
        Trade memory request = trade(20, true, 100, 1);
        vm.prank(address(77));
        (bool ok,) = address(m).call(abi.encodeCall(m.swapExactIn, (request)));
        require(!ok && z.balanceOf(address(this)) == before && pool.account(address(this)).ordinary == 1000);
    }

    function testIllegalSeedTiers() external {
        uint16[7] memory bad = [uint16(0), 1, 5, 19, 21, 101, 65535];
        for (uint256 i; i < bad.length; ++i) {
            expect(ILog.InvalidKey.selector);
            m.seedPool{value: 100 ether + (1000)}(seed(bad[i]), false);
        }
    }

    function testDataFailureIsolatedThroughManager() external {
        vm.etch(data, hex"");
        uint64 nonce = vm.getNonce(address(m));
        uint256 funds = address(this).balance;
        uint256 allowance = z.allowance(address(this), address(m));
        uint256 tokens = z.balanceOf(address(this));
        bytes32 fresh = m.poolId(address(0), address(z), 100);
        for (uint256 i; i < 2; i++) {
            expect(ILog.InvalidKey.selector);
            m.seedPool{value: 100 ether + (1000)}(seed(100), false);
            require(m.poolAddress(fresh) == address(0) && vm.getNonce(address(m)) == nonce);
            require(vm.computeCreateAddress(address(m), nonce).code.length == 0);
            require(z.allowance(address(this), address(m)) == allowance && z.balanceOf(address(this)) == tokens);
            require(address(this).balance == funds && address(m).balance == 400 ether);
        }
        Fill memory f = m.swapExactIn{value: 100}(trade(20, false, 100, 90));
        require(f.input == 100 && f.output == 90 && f.refund == 0);
        require(z.balanceOf(address(this)) == tokens + 90 && z.balanceOf(address(pool)) == 910);
        LocalAccount memory l = pool.account(address(this));
        require(l.state.reserves[0] == 274995000 && l.state.reserves[1] == 227500000);
        require(l.current[0] == 1000 && l.tags[0] == 246000);
        require(m.uiCredit(address(this), address(0)) == 1000 && m.unbatched(address(0)) == 100 ether * 250000 + 3000);
        require(address(pool).balance == 1099);
        (uint256 actual, uint256 ticks, uint256 extra, bool covered) = m.custody(address(0));
        require(covered && extra == 0 && actual == 400 ether + 1 && ticks == actual * 250000);
        pool.exitSelf(Exit(id, 1, 1000, [uint256(1099), 910], false, address(this), END));
        l = pool.account(address(this));
        require(
            l.ordinary == 0 && l.state.status == 2 && l.prior[0] == 246000 && l.current[0] == 0 && l.tags[0] == 246000
        );
        require(address(this).balance == funds + 999 && z.balanceOf(address(this)) == tokens + 1000);
        require(address(pool).balance == 0 && z.balanceOf(address(pool)) == 0);
        Seed memory reopen = seed(20);
        reopen.previousEpoch = 1;
        (, uint64 epoch,) = m.seedPool{value: 1000}(reopen, false);
        require(epoch == 2 && m.poolAddress(id) == address(pool) && data.code.length == 0);
        require(pool.account(address(this)).prior[0] == 246000 && m.unbatched(address(0)) == 100 ether * 250000 + 3000);
        require(m.uiCredit(address(this), address(0)) == 1000 && vm.getNonce(address(m)) == nonce);
    }

    function testExactOutputAndRefund() external {
        uint256 native = address(this).balance;
        uint256 tokens = z.balanceOf(address(this));
        expect(ILog.LimitViolation.selector);
        m.swapExactOut{value: 99}(trade(20, false, 90, 99));
        Fill memory f = m.swapExactOut{value: 120}(trade(20, false, 90, 120));
        require(f.input == 100 && f.refund == 20 && f.output == 90 && address(this).balance == native - 100);
        require(z.balanceOf(address(this)) == tokens + 90);
    }

    function testNativeReceiptAndCallback() external {
        (bool ok, bytes memory reason) = address(m).call{value: 1}("");
        require(!ok && keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.BadPayment.selector)));
        expect(ILog.BadPhase.selector);
        vm.prank(address(pool));
        m.fundPool(0);
        uint256 native = address(this).balance;
        uint256 tokens = z.balanceOf(address(this));
        Fill memory f = m.swapExactIn(trade(20, true, 100, 90));
        require(f.output == 90 && address(this).balance == native + 90 && z.balanceOf(address(this)) == tokens - 100);
        require(
            z.balanceOf(address(m)) == 1 && m.uiCredit(address(this), address(z)) == 1000
                && m.unbatched(address(z)) == 3000
        );
        require(address(m).balance == 400 ether && address(pool).balance == 910);
    }

    function testLiquidityAndOwner() external {
        uint256 native = address(this).balance;
        uint256 tokens = z.balanceOf(address(this));
        Add memory p = Add(id, 1, [uint256(200), 100], 100, [uint32(0), 0], address(this), END);
        (uint128 minted, uint256[2] memory paid) = m.addLiquidity{value: 200}(p);
        require(minted == 100 && paid[0] == 100 && paid[1] == 100 && address(this).balance == native - 100);
        Exit memory e = Exit(id, 1, 100, [uint256(100), 100], false, address(this), END);
        expect(ILog.ZeroShares.selector);
        vm.prank(address(0xaaaa));
        m.removeLiquidity(e);
        uint256[2] memory out = m.removeLiquidity(e);
        require(
            out[0] == 100 && out[1] == 100 && address(this).balance == native && z.balanceOf(address(this)) == tokens
        );
        require(pool.account(address(this)).ordinary == 1000);
    }

    function testCallbackFailureRollsBackRegistration() external {
        z.refuse(true);
        bytes32 fresh = m.poolId(address(0), address(z), 100);
        uint256 funds = address(this).balance;
        uint256 allowance = z.allowance(address(this), address(m));
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(z)));
        m.seedPool{value: 100 ether + (1000)}(seed(100), false);
        require(
            m.poolAddress(fresh) == address(0) && address(this).balance == funds
                && z.allowance(address(this), address(m)) == allowance
        );
    }
}

contract ManagerBoundaryTest is ManagerSetup {
    function setUp() public override {
        super.setUp();
        launch();
        z.mint(address(this), 10 ** 9);
        z.approve(address(m), 10 ** 9);
    }

    function testUIClaimAfterCreationLoss() external {
        Seed memory s = seed(100);
        s.amounts = [uint256(100000), 100000];
        m.seedPool{value: 100 ether + (100000)}(s, false);
        vm.etch(data, hex"00");
        m.swapExactIn{value: 6000}(trade(100, false, 6000, 1));
        require(m.uiCredit(address(this), address(0)) == 300000);
        uint256 before = address(this).balance;
        require(m.claimUI(address(0)) == 1 && address(this).balance == before + 1);
        require(m.uiCredit(address(this), address(0)) == 50000 && m.unbatched(address(0)) == 100 ether * 250000 + 900000);
        expect(ILog.NoProgress.selector);
        m.claimUI(address(0));
        (bool available,) = address(m).call(abi.encodeWithSignature("claimGas()"));
        require(!available);
    }

    function testUnauthorizedEnvelopesAndExpiredTerms() external {
        Seed memory s = seed(100);
        (bool ok,) = address(m).call{value: 1000}(
            abi.encodeWithSelector(
                bytes4(0xbe04e54f), s, uint256(320), address(this), uint256(0), uint256(96), uint256(0)
            )
        );
        require(!ok);
        s.deadline = 0;
        expect(ILog.Expired.selector);
        m.seedPool{value: 100 ether + (1000)}(s, false);
        require(m.poolAddress(keccak256(abi.encode(s.key))) == address(0));
    }

    function testNativeShortfallCannotUseAttachedFunds() external {
        m.seedPool{value: 100 ether + (1000)}(seed(100), false);
        vm.deal(address(m), 400 ether - 1);
        vm.expectRevert(abi.encodeWithSelector(ILog.InsufficientBacking.selector, address(0)));
        m.swapExactIn{value: 100}(trade(100, false, 100, 1));
        require(address(m).balance == 400 ether - 1 && m.unbatched(address(0)) == 100 ether * 250000 + 0);
    }

    function testFuzzManagerSwap(uint32 raw, bool ui) external {
        uint256 input = 2 + uint256(raw) % 10000;
        Seed memory s = seed(100);
        s.amounts = [uint256(100000), 100000];
        (bytes32 id,,) = m.seedPool{value: 100 ether + (100000)}(s, false);
        Trade memory t = trade(100, false, input, 1);
        if (!ui) t.ui = address(0);
        Fill memory f = m.swapExactIn{value: input}(t);
        uint256 expected = 100000 * input * 99 / (10000000 + 99 * input);
        require(f.output == expected);
        LocalAccount memory l = IIndependentPool(m.poolAddress(id)).account(address(this));
        require(
            l.state.reserves[0] == 100000 * 250000 + input * 249750
                && l.state.reserves[1] == (100000 - expected) * 250000
        );
        require(l.current[0] == input * (ui ? 50 : 100));
        require(
            m.unbatched(address(0)) == 100 ether * 250000 + input * 150
                && m.uiCredit(address(this), address(0)) == (ui ? input * 50 : 0)
        );
        require((address(m).balance - 400 ether) * 250000 == input * (ui ? 200 : 150) + l.tags[0]);
        require(m.poolAddress(id).balance + address(m).balance == 400 ether + 100000 + input);
    }
}
