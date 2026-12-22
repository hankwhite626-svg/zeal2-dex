// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkData, ISettlement} from "../src/interfaces/ZEAL2Interfaces.sol";
import {Settlement} from "../src/core/Settlement.sol";
import {PaidInventory} from "../src/core/PaidInventory.sol";
import {PriceOracle} from "../src/core/PriceOracle.sol";
import {Admission} from "../src/libraries/Admission.sol";
import {Work} from "../src/libraries/Work.sol";
import {
    IPoolManager,
    IIndependentPool,
    IPriceOracle,
    ILog,
    Seed,
    Add,
    Key,
    Hop
} from "../src/interfaces/ZEAL2Interfaces.sol";
import {Token, LocalVm} from "./Pool.t.sol";

/// @dev Isolated fixtures. No live fee or payer certificate. Never import into src.
contract PeerLab is PaidInventory {
    address private immutable home;
    address private immutable igra;
    address private immutable zeal;

    constructor(address x, address z, address manager) {
        home = manager;
        igra = x;
        zeal = z;
    }

    function legs() internal view override returns (address[4] memory) {
        return [address(0), zeal, igra, zeal];
    }

    function load(uint256[3] calldata n, bool assign) external {
        require(msg.sender == home);
        credit(0, address(0), n[0] * 250000);
        credit(0, igra, n[1] * 250000);
        credit(0, zeal, n[2] * 250000);
        if (assign) {
            require(prepare(0, legs(), 1));
            Admission.Pair[2] memory p;
            for (uint256 i; i < 2; ++i) {
                p[i] = Admission.Pair(25000000000 ether, 25000000000 ether, 100000 ether, 0.165 ether);
            }
            require(reserve(0, legs(), 1, p, 1 << 128, 1 << 128));
        }
    }

    function preview(IPriceOracle feed, uint256 funds, uint64 last) external view returns (WorkData.Request memory) {
        Work.Market memory m;
        m.asset = [address(0), igra, zeal];
        (m.anchor, m.bridge, m.pair) = feed.allocation();
        return choose(m, feed, funds, last);
    }

    function dispatch(bytes32 ticket, IPriceOracle feed, uint8 kind, uint256 funds, uint64 last)
        external
        returns (WorkData.Receipt memory)
    {
        require(msg.sender == home);
        Work.Market memory m;
        m.asset = [address(0), igra, zeal];
        return perform(ticket, ticket, ISettlement(home), m, feed, kind, funds, last);
    }
}

contract CustodyLab is Settlement {
    PeerLab public immutable peer;
    address public immutable x;
    address public immutable z;
    IPriceOracle public immutable oracle;
    uint64 public last;

    constructor(address igra, address zeal, address feed, address other) {
        x = igra;
        z = zeal;
        oracle = IPriceOracle(feed);
        peer = PeerLab(other);
    }

    function protocolConfig() external view returns (uint256[18] memory words) {
        words[0] = uint160(address(peer));
        words[1] = uint160(address(oracle));
        words[2] = uint160(x);
        words[3] = uint160(z);
        words[4] = 1;
        words[5] = uint256(poolId(address(0), z, 50));
        words[6] = uint256(poolId(x, z, 50));
        words[17] = last;
    }

    function grow(address a, address b) external payable {
        Key memory k = Key(a, b, 50);
        bytes32 id = poolId(a, b, 50);
        IIndependentPool c = IIndependentPool(registry[id]);
        bytes32 op = enter(6, 3);
        arm(op, k, [uint256(1), 1], 0);
        c.addLocal{value: msg.value}(op, Add(id, 1, [uint256(1), 1], 1, [uint32(0), 0], msg.sender, type(uint64).max));
        disarm();
        phase = 0;
    }

    function seed(address a, address b, address c) external payable {
        Key memory k = Key(a, b, 50);
        registry[poolId(a, b, 50)] = c;
        bytes32 op = enter(6, 3);
        uint256[2] memory amounts = [uint256(100000 ether), 100000 ether];
        arm(op, k, amounts, 0);
        IIndependentPool(c).seedLocal{value: msg.value}(
            op, Seed(k, 0, amounts, 1, address(this), type(uint64).max), true
        );
        disarm();
        phase = 0;
    }

    // Isolate prior consumption of transaction-wide limits without creating a credit.
    function prior(uint256 units, uint256 cost) external {
        usedUnits = units;
        usedCost = cost;
    }

    function load(uint256 n, uint256 i, uint256 y, bool assign) external payable {
        free += msg.value - n;
        Token(x).mint(address(this), i);
        Token(z).mint(address(this), y);
        polTotal[address(0)] += n * D;
        polTotal[x] += i * D;
        polTotal[z] += y * D;
        peer.load([n, i, y], assign);
    }

    function run(uint8 kind, bool failAfter) external returns (WorkData.Receipt memory r) {
        bytes32 op = enter(2, 30);
        commitment = op;
        phase |= uint256(uint160(msg.sender)) << 8;
        r = peer.dispatch(op, oracle, kind, free, last);
        require(commitment == 0 && !failAfter, "late");
        phase = 0;
    }

    // Isolated child budget probe. Failure must leave no live ticket.
    function limited(uint8 kind, uint256 limit) external returns (bool ok) {
        bytes32 op = enter(2, 30);
        commitment = op;
        phase |= uint256(uint160(msg.sender)) << 8;
        try peer.dispatch{gas: limit}(op, oracle, kind, free, last) returns (WorkData.Receipt memory r) {
            require(commitment == 0 && r.output > 0);
            ok = true;
        } catch {
            require(commitment == op);
            commitment = 0;
        }
        phase = 0;
    }

    function settle(bytes32 ticket, bytes32 op, WorkData.Request memory job) public returns (WorkData.Receipt memory) {
        if (msg.sender != address(peer) || ticket == 0 || ticket != commitment || uint8(phase) != 2) {
            revert Denied();
        }
        commitment = 0;
        phase += 5;
        WorkData.Receipt memory r = applyWork(op, job, gasleft(), address(uint160(phase >> 8)), x, z, last);
        if (job.kind == 2) last = uint64(block.timestamp);
        return r;
    }
}

interface LabVm is LocalVm {
    function computeCreateAddress(address, uint256) external view returns (address);
    function getNonce(address) external view returns (uint64);
    function txGasPrice(uint256) external;
}

contract WorkIntegrationTest {
    LabVm constant vm = LabVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    CustodyLab h;
    PeerLab peer;
    Token x;
    Token z;
    IIndependentPool a;
    IIndependentPool b;
    receive() external payable {}

    function deploy(string memory name, bytes memory args) internal returns (address result) {
        bytes memory data = bytes.concat(vm.getCode(name), args);
        require(data.length <= 49152);
        assembly ("memory-safe") { result := create(0, add(data, 32), mload(data)) }
        require(result.code.length != 0 && result.code.length <= 24576);
    }

    function setUp() external {
        vm.warp(10000);
        vm.txGasPrice(1 gwei);
        vm.deal(address(this), 1000000 ether);
        x = new Token();
        z = new Token();
        address home = vm.computeCreateAddress(address(this), vm.getNonce(address(this)) + 2);
        address feed = deploy("PriceOracle.sol:PriceOracle", abi.encode(home));
        peer = new PeerLab(address(x), address(z), home);
        h = CustodyLab(payable(deploy("WorkIntegration.t.sol:CustodyLab", abi.encode(x, z, feed, peer))));
        require(address(h) == home);
        x.mint(home, 100001 ether);
        z.mint(home, 200001 ether);
        address l = address(x) < address(z) ? address(x) : address(z);
        address r = l == address(x) ? address(z) : address(x);
        a = make(address(0), address(z));
        b = make(l, r);
        for (uint256 i = 1; i <= 3; ++i) {
            vm.warp(10000 + i * 500);
            h.grow{value: 1}(address(0), address(z));
            h.grow(l, r);
        }
        vm.warp(11800);
    }

    function make(address l, address r) private returns (IIndependentPool pool) {
        bytes memory data =
            bytes.concat(vm.getCode("IndependentPool.sol:IndependentPool"), abi.encode(Key(l, r, 50), true));
        vm.prank(address(h));
        address c;
        assembly ("memory-safe") { c := create(0, add(data, 32), mload(data)) }
        h.seed{value: l == address(0) ? 100000 ether : 0}(l, r, c);
        pool = IIndependentPool(c);
    }

    function cover() private view {
        address[3] memory assets = [address(0), address(x), address(z)];
        for (uint256 i; i < 3; ++i) {
            (,,, bool ok) = h.custody(assets[i]);
            require(ok);
        }
    }

    function testCumulativeCostAndUnitRejection() external {
        vm.txGasPrice(1100 gwei);
        h.load{value: 300 ether}(0, 0, 2000 ether, false);
        h.prior(600000, 0.66 ether);
        vm.expectRevert(abi.encodeWithSelector(ILog.CapExceeded.selector));
        h.run(2, false);
        require(h.last() == 0);
        // Isolate each cap even when the other has no prior use.
        h.prior(0, 0.7 ether);
        vm.expectRevert(abi.encodeWithSelector(ILog.CapExceeded.selector));
        h.run(2, false);
        h.prior(700000, 0);
        vm.expectRevert(abi.encodeWithSelector(ILog.CapExceeded.selector));
        h.run(2, false);
        (uint256 f, uint256 d,) = h.gasAccount(address(this));
        require(f == 300 ether && d == 0 && h.last() == 0);
        h.prior(0, 0);
        require(h.run(2, false).output > 0);
        cover();
    }

    function testMultiplePaidJobsOneClaim() external {
        vm.txGasPrice(1000 gwei);
        h.load{value: 400 ether}(100 ether, 100 ether, 200 ether, true);
        vm.warp(11801);
        uint256 first = h.run(0, false).units;
        uint256 second = h.run(1, false).units;
        (uint256 f, uint256 d,) = h.gasAccount(address(this));
        require(d == (first + second) * 1000 gwei && d <= 0.7 ether && f + d == 300 ether);
        require(h.claimGas() == d);
        cover();
    }

    function testDustSkipsRouteUntilEconomicallyUseful() external {
        h.load{value: 80 ether}(0, 10 ether, 0, false);
        vm.txGasPrice(1000 gwei);
        require(peer.preview(h.oracle(), 80 ether, 0).amount == 0);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.run(2, false);
        (uint256 free, uint256 due,) = h.gasAccount(address(this));
        require(h.last() == 0 && free == 80 ether && due == 0);
        h.load(0, 190 ether, 0, false);
        require(h.run(2, false).top >= 140 ether);
        cover();
    }

    function testNearBoundaryRecoveryWithoutRelaxingCost() external {
        h.load{value: 149.99 ether}(0, 1000 ether, 0, false);
        vm.txGasPrice(1100 gwei);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.run(2, false);
        require(h.last() == 0);
        vm.txGasPrice(1000 gwei);
        WorkData.Receipt memory r = h.run(2, false);
        require(r.top <= 150.01 ether && r.top >= 140 ether);
        cover();
    }

    function testDirectUsefulConversionAndClaim() external {
        h.load{value: 300 ether}(0, 0, 2000 ether, false);
        WorkData.Receipt memory r = h.run(2, false);
        require(r.output > 0 && r.top == 0 && h.last() == 11800);
        (uint256 f, uint256 due,) = h.gasAccount(address(this));
        require(f + due == 300 ether && due == r.units * 1 gwei && due > 0);
        require(h.claimGas() == due);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.claimGas();
        cover();
    }

    function testBridgeReservePurchaseCooldownAndRollback() external {
        h.load{value: 80 ether}(0, 2000 ether, 0, false);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "late"));
        h.run(2, true);
        require(h.last() == 0);
        WorkData.Receipt memory r = h.run(2, false);
        require(r.top == r.output && r.top <= 220 ether && r.top > 219 ether);
        require(h.unbatched(address(x)) > 0 && h.unbatched(address(z)) > 0);
        (uint256 f, uint256 due,) = h.gasAccount(address(this));
        require(f + due == 80 ether + r.top);
        vm.warp(15399);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.run(2, false);
        cover();
    }

    function testBothPhysicalMintsWithLateFailure() external {
        h.load{value: 200 ether}(100 ether, 100 ether, 200 ether, true);
        vm.warp(11801);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "late"));
        h.run(0, true);
        require(a.account(address(0)).state.pol == 100000 ether);
        h.run(1, false);
        require(peer.reserved()[0] > 0 && b.account(address(0)).state.pol > 100000 ether);
        h.run(0, false);
        require(a.account(address(0)).state.pol > 100000 ether && peer.reserved()[0] == 0);
        cover();
    }

    function testMaturityAndTopUpCannotPostponeExistingStock() external {
        h.load{value: 200 ether}(100 ether, 100 ether, 200 ether, true);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.run(0, false);
        vm.warp(11801);
        h.load{value: 10 ether}(10 ether, 10 ether, 20 ether, true);
        h.run(0, false);
        require(peer.reserved()[0] == 0 && peer.reserved()[2] == 110 ether * 250000);
        cover();
    }

    function testCooldownBoundaryAndDirectPriority() external {
        h.load{value: 300 ether}(0, 2000 ether, 0, false);
        require(peer.preview(h.oracle(), 80 ether, 8201).amount == 0);
        require(peer.preview(h.oracle(), 80 ether, 8200).minimum <= 220 ether);
        require(peer.preview(h.oracle(), 80 ether, 8200).minimum > 219 ether);
        require(peer.preview(h.oracle(), 150 ether, 8200).amount > 220 ether);
        h.load{value: 1 ether}(1 ether, 0, 0, false);
        require(peer.preview(h.oracle(), 299 ether, 0).amount == 0);
        require(peer.preview(h.oracle(), 299 ether + 1, 0).amount > 0);
    }

    function testInsufficientFundingThenRecovery() external {
        h.load(0, 2000 ether, 0, false);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.run(2, false);
        require(h.last() == 0);
        h.load{value: 1 ether}(0, 0, 0, false);
        require(h.run(2, false).top > 0);
        cover();
    }

    function testBudgetFailureRollsBackAndRetrySucceeds() external {
        h.load{value: 80 ether}(0, 2000 ether, 0, false);
        require(!h.limited(2, 350000));
        (uint256 f, uint256 due,) = h.gasAccount(address(this));
        require(f == 80 ether && due == 0 && h.last() == 0);
        require(h.limited(2, 1500000) && h.last() == 11800);
        cover();
    }

    function testThresholdTimeAndTail() external {
        h.load{value: 300 ether}(0, 1999 ether, 0, false);
        require(peer.preview(h.oracle(), 300 ether, 0).amount == 0);
        require(peer.preview(h.oracle(), 80 ether, 0).amount > 0);
        h.load(0, 1 ether, 0, false);
        require(peer.preview(h.oracle(), 300 ether, 8201).amount == 0);
        require(peer.preview(h.oracle(), 300 ether, 8200).amount > 0);
        h.load(0, 1 ether, 0, false);
        require(peer.preview(h.oracle(), 300 ether, 8199).amount > 0);
        h.run(2, false);
        require(peer.preview(h.oracle(), 300 ether, 0).amount == 0);
        cover();
    }

    function testZealPurchaseWithoutBridge() external {
        h.load{value: 10 ether}(0, 0, 1000 ether, false);
        vm.txGasPrice(2000 gwei);
        vm.etch(address(b), "");
        WorkData.Receipt memory r = h.run(2, false);
        require(r.top >= 280 ether && r.top <= 290 ether && r.output == r.top);
        cover();
    }

    function testBReservationSurvivesAnchorLossAndStaleHistory() external {
        h.load{value: 1100 ether}(1000 ether, 1000 ether, 2000 ether, true);
        uint256[4] memory beforeLocks = peer.reserved();
        bytes memory live = address(a).code;
        vm.warp(11801);
        vm.etch(address(a), "");
        require(!h.limited(1, 1250000));
        vm.etch(address(b), "");
        require(!h.limited(0, 1250000));
        require(keccak256(abi.encode(beforeLocks)) == keccak256(abi.encode(peer.reserved())));
        vm.etch(address(a), live);
        vm.warp(11800 + 7 days);
        require(!h.limited(0, 1250000));
        require(keccak256(abi.encode(beforeLocks)) == keccak256(abi.encode(peer.reserved())));
        (uint256 free, uint256 due,) = h.gasAccount(address(this));
        require(free == 100 ether && due == 0 && h.last() == 0);
        for (uint256 i; i < 4; ++i) {
            vm.warp(11800 + 7 days + i * 600);
            h.grow{value: 1}(address(0), address(z));
        }
        require(h.run(0, false).output > 0);
        require(peer.reserved()[0] == 0 && peer.reserved()[2] == beforeLocks[2]);
        cover();
    }

    function testIgraPurchaseRequiresBothMarkets() external {
        h.load{value: 10 ether}(0, 1000 ether, 0, false);
        vm.txGasPrice(2000 gwei);
        bytes memory live = address(b).code;
        vm.etch(address(b), "");
        require(!h.limited(2, 1250000));
        vm.etch(address(b), live);
        live = address(a).code;
        vm.etch(address(a), "");
        require(!h.limited(2, 1250000));
        vm.etch(address(a), live);
        require(h.last() == 0);
        vm.txGasPrice(1000 gwei);
        require(h.run(2, false).top > 0);
        cover();
    }

    function testIndependentNativeDepositWithoutBridge() external {
        h.load{value: 1100 ether}(1000 ether, 1000 ether, 2000 ether, true);
        vm.warp(11801);
        vm.etch(address(b), "");
        require(h.run(0, false).output > 0);
        require(peer.reserved()[0] == 0 && peer.reserved()[2] == 1000 ether * 250000);
        require(h.last() == 0);
        cover();
    }

    function testNoConversionBeforeEqualAssignment() external {
        h.load{value: 1100 ether}(1000 ether, 1000 ether, 2000 ether, false);
        require(peer.preview(h.oracle(), 300 ether, 0).amount == 0);
        h.load{value: 1 ether}(1 ether, 0, 0, false);
        require(peer.preview(h.oracle(), 300 ether, 0).amount == 0);
    }

    function testFourThousandFullyMintedNoSwap() external {
        h.load{value: 1100 ether}(1000 ether, 1000 ether, 2000 ether, true);
        require(peer.preview(h.oracle(), 300 ether, 0).amount == 0);
        vm.warp(11801);
        h.run(0, false);
        h.run(1, false);
        for (uint256 i; i < 4; i++) {
            require(peer.reserved()[i] == 0);
        }
        require(h.last() == 0 && h.unbatched(address(x)) == 0 && h.unbatched(address(z)) == 0);
        require(a.account(address(0)).state.pol == 101000 ether && b.account(address(0)).state.pol == 101000 ether);
        cover();
    }

    function testLargeConversionDependsOnDepth() external {
        h.load{value: 300 ether}(0, 10000 ether, 0, false);
        uint256 cap = peer.preview(h.oracle(), 300 ether, 0).amount;
        h.load(0, 90000 ether, 0, false);
        require(cap > 0 && cap < 10000 ether && peer.preview(h.oracle(), 300 ether, 0).amount == cap);
    }

    function testBalancedStockCannotBeChurned() external {
        h.load{value: 200 ether}(100 ether, 100 ether, 200 ether, false);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        h.run(2, false);
        (uint256 funds, uint256 due,) = h.gasAccount(address(this));
        require(funds == 100 ether && due == 0 && h.last() == 0);
    }

    function testFuzzExactDownstreamLimit(uint88 raw, uint64 rawCap) external pure {
        uint256 reserveIn = uint256(raw) + 1000000;
        uint256 y = reserveIn * 2;
        uint256 ceiling = uint256(rawCap) % (y / 250000);
        uint256 cap = Work.limit(reserveIn, y, ceiling, 25);
        uint256 net = cap * 248750;
        require(y * net / (reserveIn + net) / 250000 <= ceiling);
        net += 248750;
        require(
            y * net / (reserveIn + net) / 250000 > ceiling || cap == 10000 * reserveIn * 25 / (250000 * 9950 * 9975)
        );
    }
}
