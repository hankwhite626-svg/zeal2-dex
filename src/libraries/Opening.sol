// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {PoolMath} from "./PoolMath.sol";
import {Ratio} from "./Ratio.sol";

/// @dev Core opening valuation and per-asset eligibility.
library Opening {
    uint256 internal constant NON_CORE_INVENTORY_MIN = 300 ether;

    uint256 internal constant NON_CORE_OUTPUT_MIN = 300 ether;

    function meetsOutput(uint256 amount) internal pure returns (bool) {
        return amount >= NON_CORE_OUTPUT_MIN;
    }

    // Amount-only prerequisite for a single independently valued unreserved asset.
    // Never infer a price from a hint.
    function meetsMinimum(uint256 nativeValue) internal pure returns (bool) {
        return nativeValue >= NON_CORE_INVENTORY_MIN;
    }

    struct Total {
        uint256 base;
        uint256 remainder;
        uint256 fraction;
    }

    // Preserve the sub-tick fraction in units of 2^-256 native ticks across both positions.
    function include(Total memory total, uint256 ticks, uint256 price, uint256 anchor) internal pure returns (bool) {
        (bool ok, uint256 base, uint256 remainder, uint256 tail) = Ratio.parts(ticks, price, anchor, uint64(PoolMath.D));
        if (!ok) return false;
        unchecked {
            tail += total.fraction;
        }
        remainder += total.remainder + (tail < total.fraction ? 1 : 0);
        uint256 carry = remainder / PoolMath.D;
        if (base > type(uint256).max - carry || total.base > type(uint256).max - (base + carry)) return false;
        total.base += base + carry;
        total.fraction = tail;
        total.remainder = remainder % PoolMath.D;
        return true;
    }

    function evaluate(uint256[3] memory opening, uint256[3] memory live, uint256 zealToNative, uint256 igraToZeal)
        internal
        pure
        returns (uint256 eligible, uint256[3] memory selected)
    {
        for (uint256 i; i < 3; ++i) {
            selected[i] = opening[i] < live[i] ? opening[i] : live[i];
        }
        Total memory total = Total(selected[0] / PoolMath.D, selected[0] % PoolMath.D, 0);
        if (zealToNative == 0 || igraToZeal == 0 || !include(total, selected[1], igraToZeal, zealToNative)) {
            selected[1] = 0;
        }
        if (zealToNative == 0 || !include(total, selected[2], 1 << 128, zealToNative)) selected[2] = 0;
        eligible = total.base;
    }
}
