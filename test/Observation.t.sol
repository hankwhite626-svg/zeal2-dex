// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {ManagerSetup} from "./Manager.t.sol";
import {PriceOracle} from "../src/core/PriceOracle.sol";
import {Observation} from "../src/libraries/Observation.sol";
import {Ratio} from "../src/libraries/Ratio.sol";
import {Hop, IPoolManager, Sample, ObservationResult, Add} from "../src/interfaces/ZEAL2Interfaces.sol";

interface TimeVm {
    function readFileBinary(string calldata path) external view returns (bytes memory);
    function warp(uint256) external;
}

contract OracleTest is ManagerSetup {
    PriceOracle private oracle;
    TimeVm constant clock = TimeVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    uint256 constant Q = 1 << 128;

    function setUp() public override {
        clock.warp(10000);
        super.setUp();
        oracle = new PriceOracle(IPoolManager(address(m)));
        require(oracle.consult(a, 1, true, 1800).reason == 1);
        launch();
        x.mint(address(this), 200000 ether);
        z.mint(address(this), 200000 ether);
        x.approve(address(m), 200000 ether);
        z.approve(address(m), 200000 ether);
        vm.deal(address(this), 200000 ether);
    }

    function grow(uint256 nativeBase, uint256 multiple) private {
        Add memory p = Add(a, 1, [nativeBase, 4 * nativeBase], 1, [uint32(0), 0], address(this), END);
        m.addLiquidity{value: nativeBase}(p);
        p.pool = b;
        p.maxima = address(x) < address(z) ? [9 * multiple, 16 * multiple] : [16 * multiple, 9 * multiple];
        m.addLiquidity(p);
    }

    function compareAllocation() private view {
        (uint256 left, uint256 right, uint128[6] memory info) = oracle.allocation();
        ObservationResult memory native = oracle.consult(a, 1, false, 1800);
        ObservationResult memory bridge = oracle.consult(b, 1, address(x) < address(z), 1800);
        require(left == (native.valid ? native.rawRatioX128 : 0));
        require(right == (bridge.valid ? bridge.rawRatioX128 : 0));
        if (right != 0) {
            require(info[0] != 0 && info[1] != 0 && info[2] != 0 && info[3] != 0 && info[4] != 0 && info[5] != 0);
        }
    }

    function testAllocationMatchesCanonicalAcrossRingWrapAndPriceShock() external {
        grow(20000 ether, 5000 ether);
        for (uint256 i = 1; i <= 37; ++i) {
            clock.warp(10000 + 60 * i);
            grow(1, 1);
            compareAllocation();
        }
        m.swapExactIn{value: 500 ether}(trade(50, false, 500 ether, 1));
        compareAllocation();
        (uint256 left, uint256 right,) = oracle.allocation();
        require(left == 0 && right == 0);
    }

    function testPositiveShallowHistoryWithInvalidPreTradeSpot() external {
        grow(100 ether, 25 ether);
        clock.warp(10600);
        grow(1, 1);
        clock.warp(10900);
        grow(1, 1);
        clock.warp(11800);
        (uint256 left, uint256 right,) = oracle.allocation();
        require(left == Q / 4 && right == 16 * Q / 9);
        m.swapExactIn{value: 10 ether}(trade(50, false, 10 ether, 1));
        require(oracle.consult(a, 1, true, 1800).reason == 6);
        (left, right,) = oracle.allocation();
        require(left == 0 && right == 0);
    }

    function testDepthEpochAndBothDirections() external {
        require(oracle.consult(a, 1, true, 1799).reason == 7);
        require(oracle.consult(bytes32(0), 1, true, 1800).reason == 7);
        require(oracle.consult(a, 2, true, 1800).reason == 2);
        grow(10000 ether - 103, 2500 ether - 103);
        compareAllocation();
        clock.warp(10600);
        grow(1, 1);
        compareAllocation();
        clock.warp(10900);
        grow(1, 1);
        compareAllocation();
        clock.warp(11799);
        require(oracle.consult(a, 1, true, 1800).reason == 3);
        compareAllocation();
        clock.warp(11800);
        grow(1, 1);
        ObservationResult memory r = oracle.consult(a, 1, true, 1800);
        require(r.valid && r.rawRatioX128 == 4 * Q && r.start == 10000 && r.end == 11800);
        require(oracle.consult(a, 1, false, 1800).rawRatioX128 == Q / 4);
        require(oracle.consult(b, 1, address(x) < address(z), 1800).rawRatioX128 == 16 * Q / 9);
        require(oracle.consult(b, 1, address(x) > address(z), 1800).rawRatioX128 == 9 * Q / 16);
        m.swapExactIn{value: 100 ether}(trade(50, false, 100 ether, 1));
        require(oracle.consult(a, 1, true, 1800).reason == 6);
        require(oracle.consult(b, 1, true, 1800).reason == 6);
    }

    function warm() private {
        grow(20000 ether, 5000 ether);
        compareAllocation();
        clock.warp(10600);
        grow(1, 1);
        compareAllocation();
        clock.warp(10900);
        grow(1, 1);
        compareAllocation();
        clock.warp(11800);
    }

    function testValueAndInternalBridge() external {
        warm();
        Hop[] memory path = new Hop[](2);
        path[0] = Hop(address(x), address(z), 50, 1);
        path[1] = Hop(address(z), address(0), 50, 1);
        (bool ok, uint256 value, uint8 code) = oracle.valueInIKAS(address(x), 9 * 250000, path);
        // The floored Q128 price of 16/9 is strictly smaller than 16/9.
        require(ok && value == 3 && code == 0);
        (ok, value, code) = oracle.valueInIKAS(address(x), 9 * 250000 + 1, path);
        require(ok && value == 4 && code == 0);
        (bool safe, uint256 cap, uint256 minimum, uint8 why) = oracle.checkRoute(path, 9 ether);
        require(safe && cap == 9 ether && minimum == 3920499000000000000 && why == 0);
        path[1].epoch = 2;
        (ok, value, code) = oracle.valueInIKAS(address(x), 1, path);
        require(!ok && value == 0 && code == 2);
        path[1].assetIn = address(x);
        (safe, cap, minimum, why) = oracle.checkRoute(path, 9 ether);
        require(!safe && cap == 0 && minimum == 0 && why == 7);
    }

    function testReverseBridgeAndRequote() external {
        warm();
        Hop[] memory path = new Hop[](2);
        path[0] = Hop(address(0), address(z), 50, 1);
        path[1] = Hop(address(z), address(x), 50, 1);
        (bool valid, uint256 bound, uint256 floor, uint8 reason) = oracle.checkRoute(path, 4 ether);
        require(valid && bound == 4 ether && floor == 8821122750000000000 && reason == 0);
        path[1].epoch = 2;
        (valid, bound, floor, reason) = oracle.checkRoute(path, 4 ether);
        require(!valid && bound == 0 && floor == 0 && reason == 2);
    }

    function testDepthAndProjectedDeviation() external {
        warm();
        Hop[] memory path = new Hop[](1);
        path[0] = Hop(address(0), address(z), 50, 1);
        (bool ok,, uint256 floor, uint8 code) = oracle.checkRoute(path, 1 ether);
        require(ok && floor == 3940200000000000000 && code == 0);
        // Inside the 50 bps size cap but above the reverse-direction deviation.
        (ok,, floor, code) = oracle.checkRoute(path, 101 ether);
        require(!ok && floor == 0 && code == 6);
        (ok,, floor, code) = oracle.checkRoute(path, 102 ether);
        require(!ok && floor == 0 && code == 5);
        (ok,, floor, code) = oracle.checkRoute(new Hop[](3), 1);
        require(!ok && floor == 0 && code == 7);
        (ok,, floor, code) = oracle.checkRoute(new Hop[](0), 1);
        require(!ok && floor == 0 && code == 7);
    }

    function testSparseHistoryAndCurrentSample() external {
        grow(20000 ether, 5000 ether);
        for (uint256 i = 1; i <= 6; ++i) {
            compareAllocation();
            clock.warp(10000 + 100 * i);
            grow(1, 1);
        }
        compareAllocation();
        clock.warp(12200);
        grow(1, 1);
        compareAllocation();
        clock.warp(12400);
        grow(1, 1);
        require(oracle.consult(a, 1, true, 1800).reason == 1);
        compareAllocation();
        clock.warp(12401);
        ObservationResult memory r = oracle.consult(a, 1, true, 1800);
        require(r.valid && r.start == 10600);
        compareAllocation();
        clock.warp(13100);
        grow(1, 1);
        r = oracle.consult(a, 1, false, 1800);
        require(r.valid && r.start == 10600 && r.end == 13100);
    }

    function testNativeIdentityAndBadPaths() external view {
        Hop[] memory path = new Hop[](0);
        (bool ok, uint256 base, uint8 reason) = oracle.valueInIKAS(address(0), 499999, path);
        require(ok && base == 1 && reason == 0);
        (ok, base, reason) = oracle.valueInIKAS(address(z), 499999, path);
        require(!ok && base == 0 && reason == 7);
        path = new Hop[](1);
        path[0] = Hop(address(z), address(0), 5, 1);
        (ok, base, reason) = oracle.valueInIKAS(address(z), 250000, path);
        require(!ok && base == 0 && reason == 7);
        (ok, base, reason) = oracle.valueInIKAS(address(0), 250000, path);
        require(!ok && base == 0 && reason == 7);
    }

    function testRollingWindowAndStaleness() external {
        grow(10000 ether, 2500 ether);
        for (uint256 i = 1; i <= 34; ++i) {
            compareAllocation();
            clock.warp(10000 + 60 * i);
            grow(1, 1);
        }
        ObservationResult memory r = oracle.consult(a, 1, true, 1800);
        require(r.valid && r.start == 10240 && r.end == 12040);
        compareAllocation();
        clock.warp(12940);
        require(oracle.consult(a, 1, true, 1800).valid);
        compareAllocation();
        clock.warp(12941);
        require(oracle.consult(a, 1, true, 1800).reason == 4);
    }
}

contract ObservationTest {
    uint256 constant Q = 1 << 128;

    function profile(uint64 end, uint64 latest, uint256 reverse) private pure returns (ObservationResult memory) {
        Sample[] memory rows = new Sample[](4);
        rows[0].time = 1;
        rows[1].time = 1000;
        rows[2].time = latest;
        Sample memory last;
        last.time = end;
        last.low = [Q * (end - 1), reverse * (end - 1)];
        rows[3] = last;
        return Observation.read(rows, last, [uint128(1), 1], [uint128(1), 1], true, end);
    }

    function testTimeAndReverseBoundary() external pure {
        require(profile(1800, 1600, Q).reason == 3);
        require(profile(1801, 1600, Q).valid);
        require(profile(1802, 1600, Q).valid);
        require(profile(2700, 1900, Q).valid);
        require(profile(2701, 1900, Q).valid);
        require(profile(2702, 1900, Q).reason == 3);
        require(profile(1901, 1001, Q).valid);
        require(profile(1902, 1001, Q).reason == 4);
        uint256 threshold = (100 * Q + 100) / 101;
        require(profile(1801, 1600, threshold).valid);
        require(profile(1801, 1600, threshold - 1).reason == 6);
        require(profile(1801, 1600, threshold + 1).valid);
    }

    function testIndependentScale() external view {
        TimeVm reader = TimeVm(address(uint160(uint256(keccak256("hevm cheat code")))));
        uint256[8][256] memory rows = abi.decode(reader.readFileBinary("test/fixtures/ratio.bin"), (uint256[8][256]));
        for (uint256 i; i < rows.length; ++i) {
            uint256[8] memory r = rows[i];
            (bool ok, uint256 value) = Ratio.scale(r[0], r[1], r[2], uint64(r[3]), false);
            require(ok == (r[4] == 1) && value == r[5]);
            (ok, value) = Ratio.scale(r[0], r[1], r[2], uint64(r[3]), true);
            require(ok == (r[6] == 1) && value == r[7]);
        }
    }

    function testWideProduct() external pure {
        uint256 m = type(uint256).max;
        (bool ok, uint256 v) = Ratio.scale(m, m, m, 250000, false);
        require(!ok && v == 0);
        (ok, v) = Ratio.scale(m, Q, 250000 * Q, 250000, false);
        require(ok && v == m);
        (ok, v) = Ratio.scale(m, Q, 250000 * Q + 1, 250000, false);
        require(!ok && v == 0);
    }

    function testFuzzWideAverage(uint256 price, uint256 initial, uint16 elapsed) external pure {
        uint256 dt = uint256(elapsed) % 1801;
        Sample memory start;
        start.low[0] = initial;
        Sample memory cursor;
        cursor.time = uint64(dt);
        uint256 low;
        uint256 high;
        assembly ("memory-safe") {
            let product := mul(price, dt)
            let rem := mulmod(price, dt, not(0))
            low := add(product, initial)
            high := add(sub(sub(rem, product), lt(rem, product)), lt(low, initial))
        }
        cursor.high[0] = uint64(high);
        cursor.low[0] = low;
        require(Observation.average(start, cursor, 0, price, 1800) == price);
    }
}
