// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {Activation} from "../src/core/Activation.sol";
import {Key, IIndependentPool, ILog, LocalAccount} from "../src/interfaces/ZEAL2Interfaces.sol";
import {LocalVm, Token} from "./Pool.t.sol";

contract DonationToken is Token {
    mapping(address => mapping(address => uint256)) public allowance;

    function approve(address who, uint256 n) external {
        allowance[msg.sender][who] = n;
    }

    function transferFrom(address from, address to, uint256 n) external returns (bool) {
        allowance[from][msg.sender] -= n;
        balanceOf[from] -= n;
        balanceOf[to] += n;
        return true;
    }
}

contract ActivationFixture is Activation {
    constructor(Plan memory plan) Activation(plan) {}

    function dataAddress() external view returns (address) {
        return creationData;
    }
}

contract ActivationTest {
    LocalVm constant vm = LocalVm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function testBothOrders() external {
        DonationToken x = new DonationToken();
        DonationToken y = new DonationToken();
        rehearse(x, y);
        rehearse(y, x);
    }

    function rehearse(DonationToken igra, DonationToken zeal) internal {
        ActivationFixture m = new ActivationFixture(
            Activation.Plan(
                address(igra),
                address(zeal),
                address(this),
                address(this),
                address(this),
                [uint256(100), 400, 900, 1600]
            )
        );
        require(
            m.dataAddress().codehash
                == keccak256(bytes.concat(hex"00", vm.getCode("IndependentPool.sol:IndependentPool")))
        );
        bytes32 a = m.poolId(address(0), address(zeal), 50);
        bytes32 b = m.poolId(address(zeal), address(igra), 50);
        igra.mint(address(this), 900);
        zeal.mint(address(this), 2000);
        zeal.mint(address(m), 7);
        zeal.approve(address(m), 2000);
        igra.approve(address(m), 900);
        uint256 payment = 300 ether + 100;
        vm.expectRevert(abi.encodeWithSelector(ILog.BadPayment.selector));
        m.activate{value: payment - 1}();
        igra.refuse(true);
        vm.expectRevert(abi.encodeWithSelector(ILog.TransferMismatch.selector, address(igra)));
        m.activate{value: payment}();
        require(m.poolAddress(a) == address(0) && m.poolAddress(b) == address(0) && address(m).balance == 0);
        require(zeal.balanceOf(address(this)) == 2000 && zeal.allowance(address(this), address(m)) == 2000);
        igra.refuse(false);
        m.activate{value: payment}();
        require(address(m).balance == 300 ether && zeal.balanceOf(address(m)) == 7);
        require(igra.balanceOf(m.poolAddress(b)) == 900 && zeal.balanceOf(m.poolAddress(b)) == 1600);
        require(m.poolAddress(a).balance == 100 && zeal.balanceOf(m.poolAddress(a)) == 400);
        LocalAccount memory first = IIndependentPool(m.poolAddress(a)).account(address(this));
        LocalAccount memory second = IIndependentPool(m.poolAddress(b)).account(address(this));
        require(first.state.pol == 200 && second.state.pol == 1200 && first.ordinary == 0 && second.ordinary == 0);
        (uint256 free, uint256 due, uint256 target) = m.gasAccount(address(this));
        require(free == 300 ether && due == 0 && target == free);
        vm.expectRevert(abi.encodeWithSelector(ILog.Denied.selector));
        m.activate{value: payment}();
    }
}
