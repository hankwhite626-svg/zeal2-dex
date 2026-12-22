// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {ILog, Key} from "../interfaces/ZEAL2Interfaces.sol";
import {PoolMath} from "./PoolMath.sol";

library PoolId {
    function canonical(address x, address y, uint16 fee) internal pure returns (Key memory) {
        if (x == y) revert ILog.InvalidKey();
        PoolMath.fees(1, fee, false);
        return x < y ? Key(x, y, fee) : Key(y, x, fee);
    }

    function id(Key memory k) internal pure returns (bytes32) {
        if (k.asset0 >= k.asset1) revert ILog.InvalidKey();
        return keccak256(abi.encode(k));
    }
}
