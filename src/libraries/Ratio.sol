// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @dev Both ratios use Q128. Substitute 2^128 for an absent second leg.
library Ratio {
    function product(uint256 a, uint256 b) internal pure returns (uint256 high, uint256 low) {
        assembly ("memory-safe") {
            let rem := mulmod(a, b, not(0))
            low := mul(a, b)
            high := sub(sub(rem, low), lt(rem, low))
        }
    }

    /// @dev Divide the three-word product by 2^256 and then a small denominator.
    /// Preserve discarded bits for ceiling. Fail closed if the result cannot fit one word.
    function scale(uint256 x, uint256 a, uint256 b, uint64 denominator, bool up) internal pure returns (bool, uint256) {
        (bool valid, uint256 value, uint256 remainder, uint256 tail) = parts(x, a, b, denominator);
        if (up && (tail != 0 || remainder != 0)) {
            if (value == type(uint256).max) return (false, 0);
            ++value;
        }
        return (valid, value);
    }

    function parts(uint256 x, uint256 a, uint256 b, uint64 denominator)
        internal
        pure
        returns (bool, uint256, uint256, uint256)
    {
        (uint256 hi, uint256 lo) = product(x, a);
        (uint256 top, uint256 mid) = product(hi, b);
        (uint256 carry, uint256 tail) = product(lo, b);
        unchecked {
            mid += carry;
            if (mid < carry) ++top;
        }
        if (top >= denominator) return (false, 0, 0, 0);
        uint256 upper = (top << 128) + (mid >> 128);
        uint256 lower = ((upper % denominator) << 128) + (mid & type(uint128).max);
        uint256 value = ((upper / denominator) << 128) + lower / denominator;
        return (true, value, lower % denominator, tail);
    }
}
