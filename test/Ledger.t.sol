// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {StatefulIndependent} from "./defensive/StatefulIndependent.sol";
import {LaunchVm} from "./Manager.t.sol";

contract IndependentNormalLedgerReplayTest {
    LaunchVm constant vm = LaunchVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    event OperationCounts(
        uint256 operation, uint256 attempt, uint256 success, uint256 declined, uint256 skip, uint256 deferred
    );

    function testOrdinaryDeterministicLedgerReplay() external {
        vm.deal(address(this), 1000000 ether);
        StatefulIndependent h = new StatefulIndependent{value: 1000000 ether}();
        for (uint8 i; i < 36; i++) {
            uint8 actor = i % 3;
            uint8 pool = (i / 3) % 3;
            h.add(actor, pool, 0.005 ether);
            h.trade(actor, pool, 0.03 ether, i % 2 == 0);
            h.remove(actor, pool, 1);
            h.claim(actor, i % 2 == 0);
            h.process();
            require(h.echidna_independent_user_ledger());
            require(h.echidna_manager_backing());
            require(h.echidna_pools_backing_and_supply());
        }
        for (uint256 i; i < 5; i++) {
            emit OperationCounts(i, h.attempted(i), h.successful(i), h.reverted(i), h.skipped(i), h.deferred(i));
            require(h.attempted(i) == 36);
            if (i < 4) require(h.successful(i) > 0);
        }
    }
}

contract LedgerInvariant {
    LaunchVm constant vm = LaunchVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    StatefulIndependent private ledger;

    function setUp() public {
        vm.deal(address(this), 1000000 ether);
        ledger = new StatefulIndependent{value: 1000000 ether}();
    }

    function targetContracts() public view returns (address[] memory targets) {
        targets = new address[](1);
        targets[0] = address(ledger);
    }

    function invariant_independentWalletsAndCustody() external view {
        require(ledger.echidna_independent_user_ledger());
        require(ledger.echidna_manager_backing());
        require(ledger.echidna_pools_backing_and_supply());
    }
}
