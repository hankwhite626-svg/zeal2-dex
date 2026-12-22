// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {AccountingFixture} from "../Accounting.t.sol";
import {LocalVm, Token} from "../Pool.t.sol";
import {IndependentPool} from "../../src/core/IndependentPool.sol";
import {Key, ILog, Exit, Seed, LocalAccount} from "../../src/interfaces/ZEAL2Interfaces.sol";

import {PoolCreation} from "../../src/core/PoolCreation.sol";

contract CreationExperiment is AccountingFixture, PoolCreation {
    function dataAddress() external view returns (address) {
        return creationData;
    }

    function coreSeed(Key memory k) external payable returns (IndependentPool pool) {
        pool = IndependentPool(address(createPool(k, true)));
        registry[keccak256(abi.encode(k))] = address(pool);
        bytes32 op = enter(9, 20);
        arm(op, k, [msg.value, msg.value], 0);
        pool.seedLocal{value: msg.value}(
            op, Seed(k, 0, [msg.value, msg.value], 1, address(this), type(uint64).max), true
        );
        disarm();
        phase = 0;
    }

    // Local deposit boundary only. No batch scheduling or paid execution.
    function localDeposit(Key memory k) external payable {
        bytes32 op = enter(7, 35);
        arm(op, k, [msg.value, msg.value], 0);
        (uint128 minted,,) =
            IndependentPool(activePool).depositLocal{value: msg.value}(
                op, 1, [msg.value * D, msg.value * D], [uint32(0), 0]
            );
        require(minted == msg.value);
        disarm();
        phase = 0;
    }

    function create(Key memory k) external returns (IndependentPool) {
        return IndependentPool(address(createPool(k, false)));
    }
}

contract CreationTest {
    LocalVm constant vm = LocalVm(address(uint160(uint256(keccak256("hevm cheat code")))));

    receive() external payable {}

    function testPermanentFailureIsolation() external {
        bytes memory code = vm.getCode("Creation.t.sol:CreationExperiment");
        CreationExperiment m;
        assembly ("memory-safe") { m := create(0, add(code, 32), mload(code)) }
        Token t = new Token();
        Token z = new Token();
        Key memory ordinary = Key(address(0), address(t), 50);
        Key memory reserved = Key(address(0), address(z), 50);
        t.mint(address(m), 1000);
        z.mint(address(m), 1000);
        IndependentPool p = m.create(ordinary);
        m.register{value: 1000}(ordinary, p, 1000);
        IndependentPool core = m.coreSeed{value: 1000}(reserved);
        vm.etch(m.dataAddress(), hex"");
        Key memory fresh = Key(address(0), address(t), 20);
        vm.expectRevert(abi.encodeWithSelector(ILog.InvalidKey.selector));
        m.create(fresh);
        require(m.poolAddress(keccak256(abi.encode(fresh))) == address(0));
        require(m.trade{value: 100}(ordinary, address(this)) == 90);
        LocalAccount memory l = p.account(address(this));
        require(l.current[0] == 5000 && l.tags[0] == 230000 && l.state.reserves[0] == 274975000);
        require(m.uiCredit(address(this), address(0)) == 5000 && m.unbatched(address(0)) == 15000);
        uint256 opening = address(this).balance;
        p.exitSelf(
            Exit(keccak256(abi.encode(ordinary)), 1, 1000, [uint256(1099), 910], false, address(this), type(uint64).max)
        );
        require(address(this).balance == opening + 1099 && t.balanceOf(address(this)) == 1000);
        require(p.account(address(this)).prior[0] == 230000);
        z.mint(address(m), 10);
        m.localDeposit{value: 10}(reserved);
        require(
            core.account(address(this)).state.pol == 1010 && address(core).balance == 1010
                && z.balanceOf(address(core)) == 1010
        );
        require(m.dataAddress().code.length == 0 && address(m).balance == 1);
    }

    function testDataOnlyCreation() external {
        bytes memory code = vm.getCode("Creation.t.sol:CreationExperiment");
        CreationExperiment manager;
        assembly ("memory-safe") { manager := create(0, add(code, 32), mload(code)) }
        require(address(manager) != address(0));
        require(
            manager.dataAddress().codehash
                == keccak256(bytes.concat(hex"00", vm.getCode("IndependentPool.sol:IndependentPool")))
        );
        Token token = new Token();
        Key memory k = Key(address(0), address(token), 50);
        IndependentPool pool = manager.create(k);
        token.mint(address(manager), 1000);
        manager.register{value: 1000}(k, pool, 1000);
        require(pool.account(address(this)).ordinary == 1000);
        uint256 out = manager.trade{value: 100}(k, address(this));
        require(out == 90 && token.balanceOf(address(this)) == 90);
        vm.etch(manager.dataAddress(), hex"00");
        vm.expectRevert(abi.encodeWithSelector(ILog.InvalidKey.selector));
        manager.create(k);
    }
}
