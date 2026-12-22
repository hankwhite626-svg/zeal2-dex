// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkCost} from "../src/libraries/WorkCost.sol";
import {ILog} from "../src/interfaces/ZEAL2Interfaces.sol";

library W {
    // Historical arithmetic controls, excluded from the candidate payment path.
    uint256 internal constant JOB_LIMIT = 150_000;
    uint256 internal constant PRICE_LIMIT = 1100 gwei;
    uint256 internal constant TX_LIMIT = 300_000;
    uint256 internal constant COST_LIMIT = 0.3 ether;

    struct Bill {
        uint256 lower;
        uint256 upper;
        uint256 price;
        uint256 useful;
    }

    function price(Bill memory bill, uint256 usedUnits, uint256 usedCost, uint256 free)
        internal
        pure
        returns (uint256 units, uint256 cost)
    {
        if (
            bill.lower == 0 || bill.lower > bill.upper || bill.upper > JOB_LIMIT || bill.price == 0
                || bill.price > PRICE_LIMIT
        ) revert ILog.CapExceeded();
        uint256 maximum = bill.upper * bill.price;
        if (maximum > free || maximum > bill.useful / 100) revert ILog.NoProgress();
        units = bill.upper * 55 / 100;
        uint256 limit = bill.lower * 90 / 100;
        if (units > limit) units = limit;
        if (units * 100 < bill.upper * 30) revert ILog.NoProgress();
        cost = units * bill.price;
        if (usedUnits > TX_LIMIT - units || usedCost > COST_LIMIT - cost) revert ILog.CapExceeded();
    }

    // Preconditions for using the automatic trial interval are checked separately.
    function bounds(uint256 gross, uint256 refund) internal pure returns (uint256 lower, uint256 upper) {
        if (gross > JOB_LIMIT * 5 / 4 || refund > gross) revert ILog.CapExceeded();
        uint256 high = gross + 4500;
        uint256 loFloor = gross * 4 / 5;
        uint256 hiFloor = (high * 4 + 4) / 5;
        lower = loFloor < gross - refund ? loFloor : gross - refund;
        upper = hiFloor > high - refund ? hiFloor : high - refund;
    }
}

contract WorkCostTest {
    function checkMeter(uint256 spent, uint256 units) external pure {
        WorkCost.check(spent, units);
    }

    function testFuzzLocalMeter(uint32 raw, uint32 proposed) external view {
        uint256 spent = raw % 1250001;
        uint256 g = proposed % 700001;
        bool valid =
            spent >= 120000 && 100 * g >= 30 * (spent + 150000) && 100 * g <= 90 * (spent - 120000)
                && 100 * g <= 90 * (spent * 4 / 5);
        try this.checkMeter(spent, g) {
            require(valid);
        }
            catch (bytes memory reason) {
            require(!valid && bytes4(reason) == ILog.NoProgress.selector);
        }
    }

    function evaluate(W.Bill calldata b, uint256 units, uint256 cost, uint256 free)
        external
        pure
        returns (uint256, uint256)
    {
        return W.price(b, units, cost, free);
    }

    function reject(W.Bill memory b, uint256 units, uint256 cost, uint256 free, bytes4 err) private view {
        try this.evaluate(b, units, cost, free) {
            revert();
        } catch (bytes memory reason) {
            require(keccak256(reason) == keccak256(abi.encodeWithSelector(err)));
        }
    }

    function testBoundsAndRounding() external pure {
        (uint256 l, uint256 u) = W.bounds(100000, 0);
        require(l == 80000 && u == 104500);
        (l, u) = W.bounds(100001, 22000);
        require(l == 78001 && u == 83601);
        (uint256 g, uint256 q) = W.price(W.Bill(100000, 104500, 3, 31350000), 0, 0, 313500);
        require(g == 57475 && q == 172425);
    }

    function testStrictEconomicAndTransactionLimits() external view {
        W.Bill memory b = W.Bill(150000, 150000, 1100 gwei, 16.5 ether);
        (uint256 g, uint256 q) = W.price(b, 0, 0, 0.165 ether);
        require(g == 82500 && q == 0.09075 ether);
        W.price(b, 300000 - g, 0.3 ether - q, 0.165 ether);
        reject(b, 300001 - g, 0, 1 ether, ILog.CapExceeded.selector);
        reject(b, 0, 0.3 ether - q + 1, 1 ether, ILog.CapExceeded.selector);
        reject(b, 0, 0, 0.165 ether - 1, ILog.NoProgress.selector);
        b.useful--;
        reject(b, 0, 0, 1 ether, ILog.NoProgress.selector);
        b.price++;
        reject(b, 0, 0, 1 ether, ILog.CapExceeded.selector);
        reject(W.Bill(33333, 100000, 1, 1 ether), 0, 0, 1 ether, ILog.NoProgress.selector);
    }

    function testExactThirtyAndNinetyBounds() external pure {
        (uint256 units,) = W.price(W.Bill(50000, 150000, 1, 15000000), 0, 0, 150000);
        require(units == 45000);
    }

    function testFuzzEntireInterval(uint32 x, uint32 y, uint64 price) external view {
        uint256 hi = uint256(x) % 150000 + 1;
        uint256 lo = uint256(y) % hi + 1;
        uint256 p = uint256(price) % 1100 gwei + 1;
        W.Bill memory b = W.Bill(lo, hi, p, 100 ether);
        if (lo * 90 / 100 * 100 < 30 * hi || hi * 55 / 100 * 100 < 30 * hi) {
            reject(b, 0, 0, 1 ether, ILog.NoProgress.selector);
        } else {
            (, uint256 q) = W.price(b, 0, 0, 1 ether);
            require(100 * q <= 90 * lo * p && 100 * q >= 30 * hi * p);
        }
    }

    function group(bool both, uint8 kind, address asset) external {
        if (both) WorkCost.mark(0, address(0));
        WorkCost.mark(kind, asset);
    }

    function testAtomicMarksAndClassSeparation() external {
        this.group(false, 1, address(0));
        try this.group(true, 1, address(0)) {
            revert();
        } catch (bytes memory reason) {
            require(keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.NoProgress.selector)));
        }
        this.group(false, 0, address(0));
        this.group(false, 2, address(0));
        this.group(false, 2, address(10));
        try this.group(false, 2, address(10)) {
            revert();
        } catch (bytes memory reason) {
            require(keccak256(reason) == keccak256(abi.encodeWithSelector(ILog.NoProgress.selector)));
        }
    }
}
