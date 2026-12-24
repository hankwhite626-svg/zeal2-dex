// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {Opening} from "../src/libraries/Opening.sol";
import {WorkCost} from "../src/libraries/WorkCost.sol";
import {Work} from "../src/libraries/Work.sol";

contract R2Rules {
    function testOutputAndInventory() external pure {
        uint16[9] memory stock = [uint16(200), 299, 300, 350, 350, 500, 1000, 50000, 50000];
        uint32[9] memory received = [uint32(18000), 29000, 29500, 29999, 30000, 31000, 25000, 29800, 49500];
        for (uint256 i; i < 9; i++) {
            bool ok = Opening.meetsMinimum(uint256(stock[i]) * 1 ether)
                && Opening.meetsOutput(uint256(received[i]) * 0.01 ether);
            require(ok == (i == 4 || i == 5 || i == 8));
        }
    }

    function testIndependentFloorsAndCostB() external pure {
        Work.Market memory m;
        m.anchor = Work.Q / 4;
        m.bridge = Work.Q / 2;
        for (uint256 i; i < 3; ++i) {
            uint256 v = 300 ether - 1 + i;
            require(Opening.meetsOutput(v) == (i != 0));
            require(Opening.meetsMinimum(v) == (i != 0));
            require(Opening.meetsOutput(Work.nativeValue(m, 1, 2400 ether - 1 + i)) == (i != 0));
            require(Opening.meetsOutput(Work.nativeValue(m, 2, 1200 ether - 1 + i)) == (i != 0));
            uint256 c = 54 ether - 1 + i;
            require(WorkCost.affordable(5.4 ether, WorkCost.basis(c, 300 ether)) == (i != 0));
            require(WorkCost.affordable(5.4 ether, WorkCost.basis(300 ether, c)) == (i != 0));
        }
    }
}
