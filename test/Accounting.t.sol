// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {ManagerAccounting} from "../src/core/ManagerAccounting.sol";
import {IndependentPool} from "../src/core/IndependentPool.sol";
import {PoolMath as P} from "../src/libraries/PoolMath.sol";
import {PoolId} from "../src/libraries/PoolId.sol";
import {Delivery} from "../src/libraries/Delivery.sol";
import {Seed, Key, Hop, HopOrder, LocalAccount, ILog} from "../src/interfaces/ZEAL2Interfaces.sol";
import {Token, LocalVm} from "./Pool.t.sol";

// Permissionless fixture setup is isolated from the implementation.
contract AccountingFixture is ManagerAccounting {
    function register(Key memory k, IndependentPool pool, uint256 n) external payable {
        bytes32 id = PoolId.id(k);
        require(registry[id] == address(0) && msg.value == n);
        registry[id] = address(pool);
        bytes32 op = enter(6, 3);
        arm(op, k, [n, n], 0);
        pool.seedLocal{value: n}(op, Seed(k, 0, [n, n], 1, msg.sender, type(uint64).max), false);
        disarm();
        phase = 0;
    }

    function trade(Key memory k, address ui) external payable returns (uint256 b) {
        bytes32 op = enter(6, 1);
        bytes32 id = PoolId.id(k);
        IndependentPool pool = IndependentPool(registry[id]);
        LocalAccount memory l = pool.account(address(0));
        uint256 extra = surplus(address(0)) - msg.value;
        uint256 tokenExtra = surplus(k.asset1);
        uint256 a = msg.value;
        b = P.exactIn(l.state.reserves[0], l.state.reserves[1], a, k.feeBps);
        uint32 old = l.tags[0];
        (uint256 retained,) = P.feeTag(old, (ui == address(0) ? 3 : 4) * a * (k.feeBps / 2));
        arm(op, k, [a - retained, uint256(0)], 0);
        (uint32 next, uint256 fee) = pool.swapLocal{value: a - retained}(
            op, HopOrder(Hop(k.asset0, k.asset1, k.feeBps, 1), a, b, false, msg.sender, ui, false, old)
        );
        disarm();
        postFee(id, address(0), a, k.feeBps, ui, old, next, fee);
        Delivery.send(k.asset1, msg.sender, b);
        reconcile(address(0), extra);
        reconcile(k.asset1, tokenExtra);
        phase = 0;
    }

    function simulateUI(address actor) external payable {
        credits[actor][address(0)] += msg.value * D;
        uiTotal[address(0)] += msg.value * D;
    }

    function nativeFrame(Key memory k, address peer, uint256 n) external {
        registry[PoolId.id(k)] = peer;
        bytes32 op = enter(6, 1);
        arm(op, k, [uint256(0), 0], n);
    }

    function closeFrame() external {
        disarm();
        phase = 0;
    }
}

contract AccountingTest {
    LocalVm constant vm = LocalVm(address(uint160(uint256(keccak256("hevm cheat code")))));
    AccountingFixture internal manager;
    Token internal token;
    Key internal k;
    bool internal reject;

    receive() external payable {
        if (reject) revert();
    }

    function setUp() public {
        manager = new AccountingFixture();
        token = new Token();
        k = Key(address(0), address(token), 50);
        addPool(k);
    }

    function addPool(Key memory key) private {
        token.mint(address(manager), 1000000);
        bytes memory code = abi.encodePacked(vm.getCode("IndependentPool.sol:IndependentPool"), abi.encode(key, false));
        vm.prank(address(manager));
        address p;
        assembly ("memory-safe") { p := create(0, add(code, 32), mload(code)) }
        require(p != address(0));
        manager.register{value: 1000000}(key, IndependentPool(p), 1000000);
    }

    function testTwoPoolClaim() external {
        Key memory other = Key(address(0), address(token), 100);
        addPool(other);
        uint256 a = manager.trade{value: 6000}(k, address(this));
        uint256 b = manager.trade{value: 3000}(other, address(this));
        require(token.balanceOf(address(this)) == a + b);
        require(manager.uiCredit(address(this), address(0)) == 300000);
        require(manager.unbatched(address(0)) == 900000);
        uint256 before = address(this).balance;
        require(manager.claimUI(address(0)) == 1);
        require(address(this).balance == before + 1 && manager.uiCredit(address(this), address(0)) == 50000);
        (uint256 actual, uint256 assigned, uint256 extra, bool covered) = manager.custody(address(0));
        require(covered && extra == 0 && actual * 250000 == assigned && actual == 5);
    }

    function testNoUIAndTagCarry() external {
        manager.trade{value: 100}(k, address(0));
        manager.trade{value: 100}(k, address(0));
        require(address(manager).balance == 1 && manager.unbatched(address(0)) == 15000);
        vm.expectRevert(abi.encodeWithSelector(ILog.NoProgress.selector));
        manager.claimUI(address(0));
        vm.deal(address(manager), 0);
        (,, uint256 extra, bool covered) = manager.custody(address(0));
        require(!covered && extra == 0);
    }

    function testClaimRollback() external {
        manager.simulateUI{value: 100}(address(this));
        reject = true;
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(0)));
        manager.claimUI(address(0));
        uint256 due = manager.uiCredit(address(this), address(0)) / 250000;
        require(due == 100);
        reject = false;
        require(manager.claimUI(address(0)) == 100);
    }

    function testBoundReceipt() external {
        address peer = address(0x11111);
        vm.deal(peer, 100);
        (bool ok,) = address(manager).call{value: 1}("");
        require(!ok);
        manager.nativeFrame(k, peer, 5);
        (ok,) = address(manager).call{value: 5}("");
        require(!ok);
        vm.prank(peer);
        (ok,) = address(manager).call{value: 4}("");
        require(!ok);
        vm.prank(peer);
        (ok,) = address(manager).call{value: 5}("");
        require(ok);
        vm.prank(peer);
        (ok,) = address(manager).call{value: 5}("");
        require(!ok);
        manager.closeFrame();
    }
}
