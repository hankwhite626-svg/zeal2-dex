// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IndependentPool} from "../src/core/IndependentPool.sol";
import {Key, Seed, Add, Exit, LocalAccount, Hop, HopOrder, Sample, ILog} from "../src/interfaces/ZEAL2Interfaces.sol";

interface LocalVm {
    function deal(address, uint256) external;
    function etch(address, bytes calldata) external;
    function warp(uint256) external;
    function prank(address) external;
    function expectRevert(bytes calldata) external;
    function getCode(string calldata) external view returns (bytes memory);
}

contract Token {
    mapping(address => uint256) public balanceOf;
    bool public fail;

    function refuse(bool on) external {
        fail = on;
    }

    function mint(address a, uint256 n) external {
        balanceOf[a] += n;
    }

    function transfer(address to, uint256 n) external returns (bool) {
        if (fail) return false;
        balanceOf[msg.sender] -= n;
        balanceOf[to] += n;
        return true;
    }
}

// Test-only manager. This is not a protocol implementation.
contract Driver {
    LocalVm constant vm = LocalVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    Key internal key;
    uint256[2] internal amount;
    address internal armed;
    receive() external payable {}

    function create(Key memory k, bool core) external returns (IndependentPool pool) {
        bytes memory code = abi.encodePacked(vm.getCode("IndependentPool.sol:IndependentPool"), abi.encode(k, core));
        address p;
        assembly ("memory-safe") { p := create(0, add(code, 32), mload(code)) }
        require(p != address(0));
        pool = IndependentPool(p);
    }

    function arm(IndependentPool p, Key memory k, uint256 x, uint256 y) public {
        key = k;
        amount = [x, y];
        armed = address(p);
    }

    function fundPool(bytes32) external {
        require(msg.sender == armed);
        armed = address(0);
        if (key.asset0 != address(0) && amount[0] > 0) require(Token(key.asset0).transfer(msg.sender, amount[0]));
        if (amount[1] > 0) require(Token(key.asset1).transfer(msg.sender, amount[1]));
    }

    function seed(IndependentPool p, Key memory k, uint64 epoch, uint256 n, bool core) external {
        arm(p, k, n, n);
        require(
            p.seedLocal{value: k.asset0 == address(0) ? n : 0}(
                bytes32(uint256(1)), Seed(k, epoch, [n, n], 1, msg.sender, type(uint64).max), core
            ) == n
        );
    }

    function swap(IndependentPool p, bool reverse, uint256 a, uint256 b, uint256 retained, bool prior) external {
        LocalAccount memory l = p.account(msg.sender);
        Key memory k = l.state.key;
        arm(p, k, reverse ? 0 : a - retained, reverse ? a - retained : 0);
        Hop memory h = Hop(reverse ? k.asset1 : k.asset0, reverse ? k.asset0 : k.asset1, k.feeBps, l.state.epoch);
        (, uint256 fee) = p.swapLocal{value: h.assetIn == address(0) ? a - retained : 0}(
            bytes32(uint256(2)), HopOrder(h, a, b, false, msg.sender, address(77), prior, l.tags[reverse ? 1 : 0])
        );
        require(fee == retained);
    }
}

abstract contract PoolFixture {
    LocalVm constant vm = LocalVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    Driver internal d;
    Token internal token;
    Key internal k;
    IndependentPool internal p;
    receive() external payable virtual {}

    function setUp() public {
        d = new Driver();
        vm.deal(address(d), 1e30);
        token = new Token();
        token.mint(address(d), 1e30);
        k = Key(address(0), address(token), 50);
        p = d.create(k, false);
        d.seed(p, k, 0, 1000, false);
    }

    function request(Key memory key, uint128 m) internal view returns (Exit memory) {
        return Exit(keccak256(abi.encode(key)), 1, m, [uint256(0), 0], false, address(this), type(uint64).max);
    }
}

contract PoolTest is PoolFixture {
    function testSwapCustody() external {
        uint256 beforeToken = token.balanceOf(address(d));
        d.swap(p, false, 100, 90, 1, false);
        LocalAccount memory l = p.account(address(this));
        require(l.state.reserves[0] == 274975000 && l.state.reserves[1] == 910 * 250000);
        require(l.current[0] == 5000 && l.tags[0] == 230000 && l.ordinary == 1000);
        require(address(p).balance == 1099 && token.balanceOf(address(p)) == 910);
        require(token.balanceOf(address(d)) == beforeToken + 90);
    }

    function testPriceResetAndCadence() external {
        uint256 start = block.timestamp;
        vm.warp(start + 59);
        d.swap(p, false, 100, 90, 1, false);
        (Sample memory s,, uint32 n,) = p.priceHead();
        require(n == 1 && s.low[0] == 59 << 128);
        vm.warp(start + 60);
        d.swap(p, false, 100, 75, 0, false);
        (Sample[] memory rows, uint32 next, bool more) = p.samplePage(1, 0, 32);
        require(rows.length == 2 && !more && next == 2 && rows[1].time == start + 60);
        vm.expectRevert(abi.encodeWithSelector(ILog.InvalidPage.selector));
        p.samplePage(1, 0, 33);
    }

    function testDeniedAndWrongPrice() external {
        vm.expectRevert(abi.encodeWithSelector(ILog.Denied.selector));
        p.exitFor(0, address(this), request(k, 1000));
        vm.expectRevert(abi.encodeWithSelector(ILog.LimitViolation.selector));
        d.swap(p, false, 100, 91, 1, false);
        require(address(p).balance == 1000);
    }

    function testCoreDeposit() external {
        IndependentPool c = d.create(k, true);
        d.seed(c, k, 0, 1000, true);
        d.arm(c, k, 10, 10);
        vm.prank(address(d));
        c.depositLocal{value: 10}(0, 1, [uint256(2500000), 2500000], [uint32(0), 0]);
        LocalAccount memory l = c.account(address(this));
        require(
            l.state.pol == 1010 && l.ordinary == 0 && address(c).balance == 1010 && token.balanceOf(address(c)) == 1010
        );
    }
}

contract ExitTest is PoolFixture {
    bool private refuse;
    bool private nested;

    receive() external payable override {
        if (refuse) revert();
        if (nested) {
            nested = false;
            try p.exitSelf(request(k, 1)) {
                revert();
            } catch (bytes memory reason) {
                require(keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.BadPhase.selector)));
            }
        }
    }

    function testExitAndFreshEpoch() external {
        d.swap(p, false, 100, 90, 1, false);
        Exit memory e = request(k, 1000);
        (uint256[2] memory paid, uint256[2] memory tail, bool closes) = p.quoteExit(address(this), 1, 1000);
        require(closes && paid[0] == 1099 && paid[1] == 910 && tail[0] == 225000 && tail[1] == 0);
        uint256 before = address(this).balance;
        p.exitSelf(e);
        LocalAccount memory l = p.account(address(this));
        require(address(this).balance == before + 1099 && token.balanceOf(address(this)) == 910);
        require(l.prior[0] == 230000 && l.tags[0] == 230000 && l.current[0] == 0 && l.state.status == 2);
        d.seed(p, k, 1, 1000, false);
        vm.expectRevert(abi.encodeWithSelector(ILog.StaleEpoch.selector, e.pool));
        p.exitSelf(e);
        vm.expectRevert(abi.encodeWithSelector(ILog.StaleEpoch.selector, e.pool));
        p.samplePage(1, 0, 1);
        d.swap(p, false, 100, 90, 0, false);
        e.epoch = 2;
        p.exitSelf(e);
        l = p.account(address(this));
        require(l.prior[0] == 460000 && l.tags[0] == 210000 && address(p).balance == 1);
    }

    function testSecondLegRollback() external {
        token.refuse(true);
        uint256 before = address(this).balance;
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(token)));
        p.exitSelf(request(k, 1000));
        require(
            address(this).balance == before && address(p).balance == 1000 && p.account(address(this)).ordinary == 1000
        );
        token.refuse(false);
        refuse = true;
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(0)));
        p.exitSelf(request(k, 1000));
        refuse = false;
        nested = true;
        p.exitSelf(request(k, 1000));
        require(!nested && token.balanceOf(address(this)) == 1000);
    }

    function testMediatedAndAdd() external {
        d.arm(p, k, 500, 500);
        Add memory a =
            Add(keccak256(abi.encode(k)), 1, [uint256(500), 500], 500, [uint32(0), 0], address(this), type(uint64).max);
        vm.prank(address(d));
        (uint128 m,) = p.addLocal{value: 500}(0, a);
        require(m == 500 && p.account(address(this)).ordinary == 1500);
        Exit memory e = request(k, 600);
        e.recipient = address(0x123456);
        vm.prank(address(d));
        p.exitFor(0, address(this), e);
        require(
            e.recipient.balance == 600 && token.balanceOf(e.recipient) == 600
                && p.account(address(this)).ordinary == 900
        );
    }

    function testThreePoolsOffline() external {
        Token other = new Token();
        other.mint(address(d), 10000);
        Key memory pair = address(other) < address(token)
            ? Key(address(other), address(token), 20)
            : Key(address(token), address(other), 20);
        Key memory third = Key(address(0), address(token), 100);
        IndependentPool q = d.create(pair, false);
        IndependentPool r = d.create(third, false);
        d.seed(q, pair, 0, 1000, false);
        d.seed(r, third, 0, 1000, false);
        vm.etch(address(d), hex"60006000fd");
        // Neither POLManager nor PriceOracle has been deployed in this fixture.
        IndependentPool[3] memory pools = [p, q, r];
        Key[3] memory keys = [k, pair, third];
        uint256 before = address(this).balance;
        for (uint256 i; i < 3; i++) {
            IndependentPool pool = pools[i];
            require(pool.account(address(this)).ordinary == 1000);
            (uint256[2] memory partialOut,, bool closes) = pool.quoteExit(address(this), 1, 200);
            require(!closes && partialOut[0] == 200 && partialOut[1] == 200);
            pool.exitSelf(request(keys[i], 200));
            pool.exitSelf(request(keys[i], 800));
            require(pool.account(address(this)).state.status == 2);
        }
        require(
            token.balanceOf(address(this)) == 3000 && other.balanceOf(address(this)) == 1000
                && address(this).balance == before + 2000
        );
    }

    function testPermanentPairing() external {
        p = d.create(k, false);
        d.seed(p, k, 0, 1000000, false);
        d.swap(p, false, 100000, 90495, 80, false);
        require(p.account(address(this)).state.pll == 0);
        uint256 b = uint256(1099900) * 99500 / (909505 + 99500);
        d.swap(p, true, 100000, b, 80, false);
        LocalAccount memory l = p.account(address(this));
        require(l.state.pll > 0 && l.state.pol == 0);
        p.exitSelf(request(k, 1000000));
        LocalAccount memory end = p.account(address(this));
        require(end.state.status == 1 && end.state.supply == l.state.pll && end.prior[0] == 0 && end.prior[1] == 0);
    }

    function testSingleZeroAndMinima() external {
        d.swap(p, false, 100, 90, 1, false);
        Exit memory e = request(k, 1);
        vm.expectRevert(abi.encodeWithSelector(ILog.LimitViolation.selector));
        p.exitSelf(e);
        e.allowOneZero = true;
        e.minima[1] = 1;
        vm.expectRevert(abi.encodeWithSelector(ILog.LimitViolation.selector));
        p.exitSelf(e);
        e.minima[1] = 0;
        uint256[2] memory out = p.exitSelf(e);
        require(out[0] == 1 && out[1] == 0);
    }

    function testSurplusAndDeficit() external {
        vm.deal(address(p), 999);
        vm.expectRevert(abi.encodeWithSelector(ILog.InsufficientBacking.selector, address(0)));
        p.exitSelf(request(k, 1000));
        vm.deal(address(p), 1007);
        token.mint(address(p), 8);
        p.exitSelf(request(k, 1000));
        require(address(p).balance == 7 && token.balanceOf(address(p)) == 8);
    }

    function testFuzzBurn(uint16 raw) external {
        uint128 m = uint128(raw % 999) + 1;
        p.exitSelf(request(k, m));
        require(p.account(address(this)).ordinary == 1000 - m && address(p).balance == 1000 - m);
        p.exitSelf(request(k, 1000 - m));
        require(address(p).balance == 0 && token.balanceOf(address(this)) == 1000);
    }
}

contract PairingTest is PoolFixture {
    function testPriorRequiresRelease() external {
        p = d.create(k, false);
        d.seed(p, k, 0, 1000000, false);
        d.swap(p, false, 100000, 90495, 80, false);
        p.exitSelf(request(k, 1000000));
        d.seed(p, k, 1, 1000000, false);
        d.swap(p, true, 100000, 90495, 80, false);
        LocalAccount memory before = p.account(address(this));
        require(before.prior[0] == 5000000 && before.current[1] == 5000000 && before.state.pll == 0);
        uint256 b = uint256(909505) * 99500 / (1099900 + 99500);
        // The test manager supplies authorization. Oracle qualification is tested separately.
        d.swap(p, true, 100000, b, 80, true);
        LocalAccount memory afterPair = p.account(address(this));
        require(afterPair.state.pll > 0 && afterPair.prior[0] < before.prior[0] && afterPair.current[0] == 0);
    }

    function testCoreOrdinaryExit() external {
        p = d.create(k, true);
        d.seed(p, k, 0, 1000, true);
        d.arm(p, k, 100, 100);
        Add memory a =
            Add(keccak256(abi.encode(k)), 1, [uint256(100), 100], 100, [uint32(0), 0], address(this), type(uint64).max);
        vm.prank(address(d));
        p.addLocal{value: 100}(0, a);
        p.exitSelf(request(k, 100));
        LocalAccount memory end = p.account(address(this));
        require(end.state.pol == 1000 && end.state.supply == 1000 && end.state.status == 1 && end.ordinary == 0);
    }
}
