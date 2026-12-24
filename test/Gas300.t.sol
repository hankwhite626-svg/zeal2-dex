// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Opening} from "../src/libraries/Opening.sol";
import {WorkCost} from "../src/libraries/WorkCost.sol";

contract Gas300Test {
    function testPerAssetMinimum() external pure {
        uint256[15] memory values = [
            uint256(0),
            50 ether,
            99 ether,
            100 ether,
            150 ether,
            200 ether,
            250 ether,
            299 ether,
            299.99 ether,
            300 ether,
            300.01 ether,
            500 ether,
            1000 ether,
            2000 ether,
            10000 ether
        ];
        for (uint256 i; i < values.length; ++i) {
            require(Opening.meetsMinimum(values[i]) == (i >= 9));
        }
        require(!Opening.meetsMinimum(300 ether - 1) && Opening.meetsMinimum(300 ether + 1));
        // Two independent positions cannot lend one another eligibility.
        require(!Opening.meetsMinimum(200 ether) && !Opening.meetsMinimum(150 ether));
        require(Opening.meetsMinimum(500 ether) && !Opening.meetsMinimum(500 ether - 201 ether));
        require(Opening.meetsMinimum(300 ether) && !Opening.meetsMinimum(300 ether * 99 / 100));
        uint256 total;
        for (uint256 i; i < 10000; ++i) {
            total += 0.03 ether;
            require(Opening.meetsMinimum(total) == (i == 9999));
        }
    }

    function testUniformCostLimitAndRounding() external pure {
        uint256[7] memory work = [uint256(20), 100, 140, 150, 200, 300, 2000];
        uint256[7] memory caps = [uint256(0.2 ether), 1 ether, 1.4 ether, 1.5 ether, 2 ether, 3 ether, 20 ether];
        uint256 ceiling = WorkCost.MAX_WORK * 1000 gwei;
        for (uint256 i; i < 7; ++i) {
            require(work[i] * 1 ether / 10 == caps[i] * 10);
            require((caps[i] * 10 >= ceiling) == (i >= 1));
        }
        require(ceiling == 2.7 ether && (27 ether - uint256(1)) / 10 < ceiling);
        require(WorkCost.MAX_WORK * 1100 gwei == 2.97 ether);
        require(WorkCost.COST_LIMIT == 0.7 ether && WorkCost.UNIT_CAP == 700000);
    }
}
