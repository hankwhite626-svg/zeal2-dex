// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ILog} from "../interfaces/ZEAL2Interfaces.sol";

/// @dev Trial bounds only. Arithmetic cannot establish payer identity or certify a measured bill.
library WorkCost {
    uint256 internal constant INTERVAL = 14400;

    function due(uint64 last) internal view returns (bool) {
        return last == 0 || block.timestamp >= uint256(last) + INTERVAL;
    }

    function affordable(uint256 cost, uint256 value) internal pure returns (bool) {
        return cost <= value / 10;
    }

    // R2 requires the lower of input and final output values.
    function basis(uint256 input, uint256 output) internal pure returns (uint256) {
        return input < output ? input : output;
    }

    uint256 internal constant TARGET = 300 ether;
    uint256 internal constant DIRECT = 299 ether;
    uint256 internal constant PURCHASE = 150 ether;
    uint256 internal constant LOCAL_CHAIN = 31337;
    uint256 internal constant CHILD = 2_500_000;
    uint256 internal constant RETURN_RESERVE = 20_000;
    // Both nested calls retain gas under EIP-150. Budget each holdback
    // at the full child limit to avoid billing unused ancestor gas.
    uint256 internal constant METER = CHILD - 2 * (CHILD / 64);
    uint256 internal constant MAX_WORK = 2_700_000;
    uint256 internal constant UNIT_CAP = 700_000;

    uint256 internal constant GALLEON = 38836;

    function priceLimit() internal view returns (uint256) {
        if (block.chainid == LOCAL_CHAIN) return PRICE_LIMIT;
        return block.chainid == GALLEON ? 2000 gwei : 0;
    }

    function costLimit() internal view returns (uint256) {
        if (block.chainid == LOCAL_CHAIN) return COST_LIMIT;
        return block.chainid == GALLEON ? 1.4 ether : 0;
    }

    // Direct sender-paid transactions only. Network inclusion and billing require separate validation.
    function direct(address actor) internal view returns (bool) {
        return tx.gasprice != 0 && tx.gasprice <= priceLimit() && actor == tx.origin && actor.code.length == 0;
    }

    // Reject rather than extrapolate outside the local refund and overhead envelope.
    function check(uint256 spent, uint256 units) internal pure {
        uint256 lower = spent * 4 / 5;
        if (spent < 120000) revert ILog.NoProgress();
        if (spent - 120000 < lower) lower = spent - 120000;
        if (units * 100 > lower * 90 || units * 100 < (spent + 150000) * 30) revert ILog.NoProgress();
    }

    // The caller validates the network and nonzero transaction price.
    function clip(uint256 raw, uint256 unitsLeft, uint256 costLeft, uint256 price) internal pure returns (uint256) {
        return basis(basis(raw, unitsLeft), costLeft / price);
    }

    function forecast() internal view returns (uint256) {
        return tx.gasprice == 0 ? 1 : MAX_WORK * tx.gasprice;
    }

    uint256 internal constant PRICE_LIMIT = 1100 gwei;
    uint256 internal constant COST_LIMIT = 0.7 ether;

    function mark(uint8 kind, address asset) internal {
        if (kind > 2 || (kind < 2 && asset != address(0))) revert ILog.InvalidWitness();
        bytes32 key = keccak256(abi.encode(keccak256("ZEAL2/06/paid-purpose/A3"), kind, asset));
        if (uint256(key) <= 18) revert ILog.InvalidWitness();
        uint256 prior;
        assembly ("memory-safe") {
            prior := tload(key)
            tstore(key, 1)
        }
        if (prior != 0) revert ILog.NoProgress();
    }
}
