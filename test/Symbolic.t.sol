// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PoolMath as P} from "../src/libraries/PoolMath.sol";

// Symbolic properties over documented bounded normal arithmetic.
// Each rate is checked for both possible UI settings.
contract IndependentSymbolicMath {
    uint256 constant D = 250000;

    function check_fee_split_20(uint32 amount, bool ui) external pure {
        feeSplit(amount, 20, ui);
    }

    function check_fee_split_50(uint32 amount, bool ui) external pure {
        feeSplit(amount, 50, ui);
    }

    function check_fee_split_100(uint32 amount, bool ui) external pure {
        feeSplit(amount, 100, ui);
    }

    function feeSplit(uint256 amount, uint256 rate, bool ui) internal pure {
        P.Fees memory f = P.fees(amount, rate, ui);
        uint256 total = amount * rate * 25;
        assert(f.lp + f.pol + f.pll + f.ui == total);
        assert(f.lp * 10 == total * 9);
        assert(f.pol * 100 == total * 6);
        assert(f.ui * 100 == (ui ? total * 2 : 0));
        assert(f.pll * 100 == (ui ? total * 2 : total * 4));
    }

    function check_deposit_rounding(uint32 rawTag, uint32 debit) external pure {
        uint256 tag = uint256(rawTag) % D;
        (uint256 units, uint256 next) = P.depositTag(tag, debit);
        assert(next < D);
        assert(units * D + next == tag + debit);
    }

    function check_fee_rounding(uint32 rawTag, uint32 credit) external pure {
        uint256 tag = uint256(rawTag) % D;
        (uint256 units, uint256 next) = P.feeTag(tag, credit);
        assert(next < D);
        assert(tag + units * D == uint256(credit) + next);
    }

    function check_full_payout(uint32 rawReserve) external pure {
        uint256 reserve = rawReserve;
        uint256 payout = P.payout(reserve, 1, 1);
        assert(payout * D <= reserve);
        assert(reserve - payout * D < D);
    }
}
import {WorkCost} from "../src/libraries/WorkCost.sol";
import {Opening} from "../src/libraries/Opening.sol";

contract SymbolicDraft9 {
    function check_cost(uint96 value, uint64 price) external pure {
        uint256 h = WorkCost.MAX_WORK * uint256(price);
        assert(WorkCost.affordable(h, value) == (h * 10 <= value));
    }

    function check_tranche(uint96 value) external pure {
        assert(Opening.meetsOutput(value) == (value >= 300 ether));
    }

    function check_basis(uint96 input, uint96 output) external pure {
        uint256 v = WorkCost.basis(input, output);
        assert(v <= input && v <= output && (v == input || v == output));
    }
}
