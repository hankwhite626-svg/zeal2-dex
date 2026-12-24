// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {WorkCost} from "../src/libraries/WorkCost.sol";

contract R3Test {
    function testVectors() external pure {
        uint256[10] memory m = [
            uint256(500000), 800000, 1000000, 1200000, 1272727, 1272728, 1300000, 1500000, 2000000, 2500000
        ];
        uint256[10] memory expected = [
            uint256(275000), 440000, 550000, 660000, 699999, 700000, 700000, 700000, 700000, 700000
        ];
        for (uint256 i; i < m.length; ++i) {
            require(WorkCost.clip(m[i] * 55 / 100, 700000, 1.4 ether, 2000 gwei) == expected[i]);
        }
        require(WorkCost.CHILD == 2500000 && WorkCost.MAX_WORK == 2700000);
    }

    function testFuzzRemaining(uint32 m, uint32 u, uint64 c, uint64 p) external pure {
        uint256 price = 1 + uint256(p) % 2000 gwei;
        uint256 cost = uint256(c) % 1400000000000000001;
        uint256 units = u % 700001;
        uint256 raw = (uint256(m) % 2500001) * 55 / 100;
        uint256 g = WorkCost.clip(raw, 700000 - units, 1.4 ether - cost, price);
        require(g <= raw && g + units <= 700000 && cost + g * price <= 1.4 ether);
        require(g == raw || g + units == 700000 || cost + (g + 1) * price > 1.4 ether);
    }
}
