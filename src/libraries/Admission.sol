// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PoolMath} from "./PoolMath.sol";
import {Opening} from "./Opening.sol";

/// @dev Inputs are verified protocol values, never caller proposals. Pair order follows the four reservation legs.
import {WorkCost} from "./WorkCost.sol";

library Admission {
    struct Pair {
        uint128 x;
        uint128 zeal;
        uint128 supply;
        uint256 liability;
    }

    function forecast(Pair memory core, uint256 left, uint256 right, uint256 leftPrice, uint256 anchor, bool native)
        private
        pure
        returns (bool)
    {
        if (core.liability == 0 || left == 0 || right == 0) return false;
        PoolMath.Mint memory mint = PoolMath.mint(core.x, core.zeal, core.supply, left, right, false);
        if (mint.shares == 0) return false;
        Opening.Total memory total;
        if (native) {
            total.base = mint.x / PoolMath.D;
            total.remainder = mint.x % PoolMath.D;
        } else if (!Opening.include(total, mint.x, leftPrice, anchor)) {
            return false;
        }
        if (!Opening.include(total, mint.y, 1 << 128, anchor)) return false;
        return WorkCost.affordable(core.liability, total.base);
    }

    /// @dev Forecast only the proposed row. Ignore other sources and any unspent principal.
    function passes(Pair[2] memory cores, uint256[4] memory legs, uint256 zealToNative, uint256 igraToZeal)
        internal
        pure
        returns (bool)
    {
        return zealToNative != 0 && igraToZeal != 0 && forecast(cores[0], legs[0], legs[1], 0, zealToNative, true)
            && forecast(cores[1], legs[2], legs[3], igraToZeal, zealToNative, false);
    }
}
