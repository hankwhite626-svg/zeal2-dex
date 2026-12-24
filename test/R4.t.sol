// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {BoundFixture, ReserveVm} from "./BoundPOL.t.sol";
import {IIndependentPool, ILog, Seed, Exit} from "../src/interfaces/ZEAL2Interfaces.sol";

contract R4CreationTest is BoundFixture {
    address constant SERVICE = address(0xAABB);
    address constant OWNER = address(0xCAFE);

    function prepare(uint256 price) private returns (Seed memory s) {
        s = seed(20);
        s.recipient = OWNER;
        vm.deal(SERVICE, 500 ether);
        z.mint(SERVICE, 1000);
        vm.prank(SERVICE);
        z.approve(address(m), 1000);
        ReserveVm(address(vm)).txGasPrice(price);
    }

    function testServiceAbovePOLPrice() external {
        Seed memory s = prepare(1101 gwei);
        ReserveVm(address(vm)).prank(SERVICE, SERVICE);
        (bytes32 id,, uint128 shares) = m.seedPool{value: 100 ether + 1000}(s, true);
        IIndependentPool pool = IIndependentPool(m.poolAddress(id));
        require(shares == 1000 && pool.account(OWNER).ordinary == shares && pool.account(SERVICE).ordinary == 0);
        require(SERVICE.balance == 450 ether - 1000 && m.uiCredit(SERVICE, address(0)) == 0);
        require(m.unbatched(address(0)) == 50 ether * D);
    }

    function testZeroPriceCannotReceiveServiceFee() external {
        Seed memory s = prepare(0);
        expect(ILog.Denied.selector);
        ReserveVm(address(vm)).prank(SERVICE, SERVICE);
        m.seedPool{value: 100 ether + 1000}(s, true);
        require(SERVICE.balance == 500 ether && z.balanceOf(SERVICE) == 1000);
    }

    function testCodeBearingOriginDenied() external {
        Seed memory s = prepare(1 gwei);
        vm.etch(SERVICE, hex"00");
        expect(ILog.Denied.selector);
        ReserveVm(address(vm)).prank(SERVICE, SERVICE);
        m.seedPool{value: 100 ether + 1000}(s, true);
        require(m.poolAddress(keccak256(abi.encode(s.key))) == address(0));
    }

    function testIndirectServiceDenied() external {
        Seed memory s = prepare(1 gwei);
        expect(ILog.Denied.selector);
        ReserveVm(address(vm)).prank(SERVICE, OWNER);
        m.seedPool{value: 100 ether + 1000}(s, true);
        require(m.poolAddress(keccak256(abi.encode(s.key))) == address(0));
    }

    function testServiceCannotUseRecipientAllowance() external {
        Seed memory s = prepare(1 gwei);
        z.mint(OWNER, 1000);
        vm.prank(OWNER);
        z.approve(address(m), 1000);
        vm.prank(SERVICE);
        z.approve(address(m), 0);
        ReserveVm(address(vm)).prank(SERVICE, SERVICE);
        (bool success,) = address(m).call{value: 100 ether + 1000}(abi.encodeCall(m.seedPool, (s, true)));
        require(!success && z.balanceOf(OWNER) == 1000 && z.allowance(OWNER, address(m)) == 1000);
        require(m.poolAddress(keccak256(abi.encode(s.key))) == address(0));
    }

    function testReopenRejectsSecondFee() external {
        Seed memory s = prepare(1 gwei);
        s.recipient = address(this);
        (bytes32 id,, uint128 minted) = m.seedPool{value: 100 ether + 1000}(s, false);
        m.removeLiquidity(Exit(id, 1, minted, [uint256(1), 1], false, address(this), END));
        s.previousEpoch = 1;
        expect(ILog.BadPayment.selector);
        m.seedPool{value: 100 ether + 1000}(s, true);
        (, uint64 epoch,) = m.seedPool{value: 1000}(s, true);
        require(epoch == 2 && m.unbatched(address(0)) == 100 ether * D);
    }
}
