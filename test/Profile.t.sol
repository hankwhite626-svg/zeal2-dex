// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {WorkCost} from "../src/libraries/WorkCost.sol";
import {ManagerSetup} from "./Manager.t.sol";

interface BillingVm {
    function txGasPrice(uint256) external;
    function prank(address, address) external;
}

contract ProfileTest is ManagerSetup {
    function direct() external view returns (bool) {
        return WorkCost.direct(msg.sender);
    }

    function testBillingProfiles() external {
        BillingVm gasVm = BillingVm(address(vm));
        address actor = address(0x1234);
        uint256[4] memory chains = [uint256(31337), 38836, 38833, 123];
        for (uint256 i; i < chains.length; ++i) {
            vm.chainId(chains[i]);
            uint256 price = i == 0 ? 1100 gwei : i == 1 ? 2000 gwei : 0;
            uint256 cost = i == 0 ? 0.7 ether : i == 1 ? 1.4 ether : 0;
            (,,,,,,,,, bool enabled,, uint256 limit,, uint256 cap,) = m.protocolConfig();
            require(enabled == (i < 2) && price == limit && cost == cap);
            gasVm.txGasPrice(price == 0 ? 1 gwei : price);
            gasVm.prank(actor, actor);
            require(this.direct() == enabled);
            gasVm.prank(actor, address(0x3456));
            require(!this.direct());
            gasVm.txGasPrice(price + 1);
            gasVm.prank(actor, actor);
            require(!this.direct());
        }
    }
}
