// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PriceOracle} from "../src/core/PriceOracle.sol";
import {IPoolManager} from "../src/interfaces/ZEAL2Interfaces.sol";
import {BoundFixture, ReserveVm} from "./BoundPOL.t.sol";
import {DonationToken} from "./Activation.t.sol";
import {
    Key,
    Add,
    Trade,
    Hop,
    Seed,
    IPriceOracle,
    WorkData,
    Outcome,
    Hints
} from "../src/interfaces/ZEAL2Interfaces.sol";
import {WorkCost} from "../src/libraries/WorkCost.sol";
import {Opening} from "../src/libraries/Opening.sol";

contract Draft9Test is BoundFixture {
    ReserveVm constant clock = ReserveVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    address constant payer = address(0xAAFF);
    uint256 constant depth = 10000000000 ether;
    DonationToken n;
    DonationToken u;
    bytes32 firstId;
    bytes32 secondId;
    event SaleResult(uint256 fee, bool two, uint256 input, uint256 output, uint256 paid, uint256 used);

    function fund() internal returns (DonationToken t) {
        t = new DonationToken();
        t.mint(address(this), 4 * depth);
        t.approve(address(m), type(uint256).max);
    }

    function seedMarket(address i, address j, uint16 rate) internal returns (bytes32 id) {
        Key memory k = i < j ? Key(i, j, rate) : Key(j, i, rate);
        prepareSeed();
        (id,,) =
            m.seedPool{value: 100 ether + (k.asset0 == address(0) ? depth : 0)}(Seed(k, 0, [depth, depth], 1, address(this), END), false);
        checkSeed();
    }

    function addMarket(bytes32 id, uint256 value) internal {
        m.addLiquidity{value: value * 10}(
            Add(id, 1, [uint256(10), 10], 1, [uint32(249999), 249999], address(this), END)
        );
    }

    function setupSale(uint16 fee, bool two) internal {
        vm.deal(address(this), 10 * depth);
        clock.warp(10000);
        x.mint(address(this), 1000);
        x.approve(address(m), 1000);
        n = fund();
        if (two) u = fund();
        firstId = seedMarket(address(n), address(u), fee);
        if (two) secondId = seedMarket(address(u), address(0), fee);
        uint256 amount = 4000000 ether * 100 / fee;
        m.swapExactIn(Trade(Hop(address(n), address(u), fee, 1), amount, 1, address(this), address(0), END));
        require(m.unbatched(address(n)) == 2400 ether * D);
        for (uint256 i; i < 3; i++) {
            clock.warp(i == 0 ? 10001 : i == 1 ? 10600 : 10901);
            m.addLiquidity{value: 1}(Add(a, 1, [uint256(1), 4], 1, [uint32(249999), 249999], address(this), END));
            m.addLiquidity(
                Add(
                    b,
                    1,
                    address(x) < address(z) ? [uint256(9), 16] : [uint256(16), 9],
                    1,
                    [uint32(249999), 249999],
                    address(this),
                    END
                )
            );
            addMarket(firstId, two ? 0 : 1);
            if (two) addMarket(secondId, 1);
        }
        clock.warp(11801);
        clock.txGasPrice(1 gwei);
        for (uint256 i; i < 6; i++) {
            pol.processPOL();
        }
    }

    function sale(uint16 fee, bool two) internal {
        setupSale(fee, two);
        (WorkData.Request memory job, uint256 lower) = IPriceOracle(bindings.oracle).reprice(10);
        require(lower >= 2000 ether && job.amount > 0, "price");
        uint256 beforeN = n.balanceOf(address(m));
        address finalPool = m.poolAddress(two ? secondId : firstId);
        uint256 native = finalPool.balance;
        uint256 beforeGas = gasleft();
        clock.prank(payer, payer);
        require(pol.processPOL() == Outcome.Complete, "settle");
        emit SaleResult(fee, two, job.amount, job.minimum, payer.balance, beforeGas - gasleft());
        require(native - finalPool.balance == job.minimum);
        require(beforeN - n.balanceOf(address(m)) == job.amount - (job.amount * fee * 3 / 2 + D - 1) / D);
        (uint256 free,) = m.gasReserve();
        require(payer.balance > 0 && free + payer.balance == 300 ether);
        (,,,,,,,,,,,,,, uint64 last) = m.protocolConfig();
        require(last == 11801);
        for (uint256 i; i < 3; i++) {
            (,, uint256 extra, bool ok) = m.custody(i == 0 ? address(0) : i == 1 ? address(n) : address(u));
            require(ok && extra == 0);
        }
    }

    function testSingle20() external {
        sale(20, false);
    }

    function testSingle50() external {
        sale(50, false);
    }

    function testSingle100() external {
        sale(100, false);
    }

    function testDouble20() external {
        sale(20, true);
    }

    function testDouble50() external {
        sale(50, true);
    }

    function testDouble100() external {
        sale(100, true);
    }

    function testSecondLegRollbackAndRecovery() external {
        setupSale(100, true);
        uint256 beforeN = n.balanceOf(address(m));
        uint256 beforeU = u.balanceOf(m.poolAddress(firstId));
        vm.deal(m.poolAddress(secondId), 0);
        clock.prank(payer, payer);
        require(pol.processPOL() == Outcome.Deferred);
        require(beforeN == n.balanceOf(address(m)) && beforeU == u.balanceOf(m.poolAddress(firstId)));
        (,,,,,,,,,,,,,, uint64 last) = m.protocolConfig();
        require(last == 0 && payer.balance == 0);
        vm.deal(m.poolAddress(secondId), depth + 30);
        for (uint256 i; i < 16; i++) {
            clock.prank(payer, payer);
            pol.processPOL();
        }
        require(payer.balance > 0);
    }

    function dueNow() external view returns (bool) {
        return WorkCost.due(30000);
    }

    function testExactBoundaries() external {
        for (uint256 i; i < 3; i++) {
            clock.warp(30000 + 14399 + i);
            require(this.dueNow() == (i != 0));
            require(WorkCost.affordable(5.4 ether, 54 ether - 1 + i) == (i != 0));
            require(Opening.meetsMinimum(300 ether - 1 + i) == (i != 0));
            uint256[3] memory amounts = [(2000 ether - 1 + i) * D, uint256(0), 0];
            (uint256 v,) = Opening.evaluate(amounts, amounts, 0, 0);
            require((v >= 2000 ether) == (i != 0));
        }
    }

    function testDuplicateHintCannotMoveCursor() external {
        Hints memory h;
        h.routes = new Hop[][](2);
        for (uint256 i; i < 2; i++) {
            h.routes[i] = new Hop[](1);
            h.routes[i][0] = Hop(address(z), address(0), 100, 1);
        }
        (bool ok,) = address(pol).call(abi.encodeCall(pol.processPOLWithHints, (h)));
        require(!ok);
        require(pol.processPOL() == Outcome.Deferred);
    }

    function testFuzzCostAndTranche(uint96 raw, uint64 price, uint96 other) external pure {
        uint256 cost = uint256(price) * WorkCost.MAX_WORK;
        uint256 v = WorkCost.basis(raw, other);
        require(WorkCost.affordable(cost, v) == (cost * 10 <= raw && cost * 10 <= other));
        require(Opening.meetsOutput(raw) == (raw >= 300 ether));
    }

    function testReservePriceAndDirectBoundaries() external pure {
        uint256 h = WorkCost.MAX_WORK * 2000 gwei;
        for (uint256 i; i < 3; i++) {
            require((h - 1 + i >= h) == (i != 0));
            require((150 ether - 1 + i < WorkCost.PURCHASE) == (i == 0));
            require((299 ether - 1 + i <= WorkCost.DIRECT) == (i <= 1));
            require((1.4 ether - 1 + i <= 1400000000000000000) == (i <= 1));
            require((700000 - 1 + i <= WorkCost.UNIT_CAP) == (i <= 1));
        }
    }

    function testStaleWindowNoReward() external {
        setupSale(50, true);
        clock.warp(15000);
        clock.prank(payer, payer);
        require(pol.processPOL() == Outcome.Deferred);
        require(payer.balance == 0);
        (,,,,,,,,,,,,,, uint64 last) = m.protocolConfig();
        require(last == 0);
    }

    function testUnavailableAssetThenGrowthAndRecovery() external {
        // The older asset has income and no history. A later asset has a verified path.
        vm.deal(address(this), 10 * depth);
        DonationToken stale = fund();
        seedMarket(address(stale), address(0), 100);
        m.swapExactIn(Trade(Hop(address(stale), address(0), 100, 1), 4000000 ether, 1, address(this), address(0), END));
        uint256 staleTicks = m.unbatched(address(stale));
        setupSale(50, false);
        (bytes32 first, uint256 count) = m.neighbor(address(m), 0);
        require(count == 2 && address(uint160(uint256(first))) == address(stale));
        seedMarket(address(n), address(0), 20);
        (, count) = m.neighbor(address(n), 0);
        require(count == 2);
        for (uint256 i; i < 16; i++) {
            clock.prank(payer, payer);
            pol.processPOL();
        }
        require(m.unbatched(address(stale)) == staleTicks && m.unbatched(address(n)) < 2400 ether * D);
        require(payer.balance > 0);
    }

    function testOpeningIncrementExcludedOnExecutionTurn() external {
        setupSale(100, false);
        // The proposal quoted before this trade excludes any subsequent increment.
        (WorkData.Request memory request,) = IPriceOracle(bindings.oracle).reprice(10);
        uint256 ticks = m.unbatched(address(n));
        n.mint(payer, 1 ether);
        clock.prank(payer, payer);
        n.approve(address(m), 1 ether);
        clock.prank(payer, payer);
        m.swapExactIn(Trade(Hop(address(n), address(0), 100, 1), 1 ether, 1, address(this), address(0), END));
        require(m.availableIncome(address(n)) == m.unbatched(address(n)));
        uint256 sold = (ticks + 150 ether - m.unbatched(address(n))) / (D - 150);
        require(payer.balance > 0 && sold >= request.amount && sold - request.amount < 1000000000000);
    }
}

contract ValuationHarness is PriceOracle {
    constructor() PriceOracle(IPoolManager(address(1))) {}

    function product(uint256 amount, uint256[4] memory ratios) external pure returns (uint256) {
        return normalized(amount, ratios, 250000);
    }
}

contract RatioRegression {
    ValuationHarness internal price = new ValuationHarness();

    function testFuzzFourRatios(uint96 amount, uint24 a, uint24 b, uint24 c, uint24 d) external view {
        uint256[4] memory quotes = [uint256(a) << 116, uint256(b) << 116, uint256(c) << 116, uint256(d) << 116];
        require(price.product(amount, quotes) == uint256(amount) * a * b * c * d / (1 << 48) / 250000);
    }

    function testOverflowIsUnavailable() external view {
        uint256 m = type(uint256).max;
        require(price.product(m, [m, m, m, m]) == 0);
    }
}
