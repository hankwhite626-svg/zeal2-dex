// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {IndependentPool} from "./IndependentPool.sol";
import {IIndependentPool, ILog, Key} from "../interfaces/ZEAL2Interfaces.sol";

/// @dev The deployed code is STOP followed by immutable pool initcode.
contract PoolCreationData {
    constructor() {
        bytes memory data = bytes.concat(hex"00", type(IndependentPool).creationCode);
        assembly ("memory-safe") { return(add(data, 32), mload(data)) }
    }
}

/// @dev Inherit in the manager. Only its constructor can bind the data address.
abstract contract PoolCreation {
    address internal immutable creationData;
    bytes32 internal immutable creationHash;

    constructor() {
        address store = address(new PoolCreationData());
        if (store.code.length <= 1) revert ILog.InvalidKey();
        creationData = store;
        creationHash = store.codehash;
    }

    function createPool(Key memory k, bool core) internal returns (IIndependentPool pool) {
        address store = creationData;
        if (store.codehash != creationHash) revert ILog.InvalidKey();
        // Assemble the same four static constructor words directly after the
        // verified template. CREATE consumes the temporary buffer synchronously.
        assembly ("memory-safe") {
            let ptr := mload(0x40)
            let size := sub(extcodesize(store), 1)
            extcodecopy(store, ptr, 1, size)
            let args := add(ptr, size)
            mcopy(args, k, 96)
            mstore(add(args, 96), core)
            pool := create(0, ptr, add(size, 128))
        }
        if (address(pool) == address(0)) revert ILog.InvalidKey();
    }
}
