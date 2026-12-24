// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {ILog} from "../interfaces/ZEAL2Interfaces.sol";

library Delivery {
    function funds(address asset, address owner) internal view returns (uint256 amount) {
        if (asset == address(0)) return owner.balance;
        bytes memory data = abi.encodeWithSignature("balanceOf(address)", owner);
        bool ok;
        assembly ("memory-safe") {
            ok := staticcall(gas(), asset, add(data, 32), mload(data), 0, 32)
            ok := and(ok, eq(returndatasize(), 32))
            amount := mload(0)
        }
        if (!ok) revert ILog.TransferMismatch(asset);
    }

    // Accept empty return data or one exact true word for both ERC20 methods.
    function transferToken(address asset, bytes memory data) internal returns (bool ok) {
        assembly ("memory-safe") {
            ok := call(gas(), asset, 0, add(data, 32), mload(data), 0, 32)
            ok := and(ok, or(iszero(returndatasize()), and(eq(returndatasize(), 32), eq(mload(0), 1))))
        }
    }

    function send(address asset, address to, uint256 amount) internal {
        if (amount == 0) return;
        if (to == address(0) || to == address(this)) revert ILog.Denied();
        uint256 fromBefore = funds(asset, address(this));
        uint256 toBefore = funds(asset, to);
        bool ok;
        if (asset == address(0)) {
            (ok,) = to.call{value: amount}("");
        } else {
            bytes memory data = abi.encodeWithSignature("transfer(address,uint256)", to, amount);
            ok = transferToken(asset, data);
        }
        if (
            !ok || fromBefore < amount || funds(asset, address(this)) != fromBefore - amount
                || toBefore > type(uint256).max - amount || funds(asset, to) != toBefore + amount
        ) revert ILog.TransferMismatch(asset);
    }
}
