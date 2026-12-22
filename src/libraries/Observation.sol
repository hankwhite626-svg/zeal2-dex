// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Sample, ObservationResult} from "../interfaces/ZEAL2Interfaces.sol";

/// @dev Chapter 07 candidate profile. Input rows come from the registered pool in chronological order.
library Observation {
    function average(Sample memory first, Sample memory cursor, uint256 i, uint256 spot, uint64 end)
        internal
        pure
        returns (uint256)
    {
        uint256 dt = end - first.time;
        uint256 tail = end - cursor.time;
        // Split at bit 128. Each intermediate fits because the interval is at most 2700 seconds.
        uint256 mask = type(uint128).max;
        uint256 bottom = (cursor.low[i] & mask) + (spot & mask) * tail;
        uint256 top = (uint256(cursor.high[i]) << 128) + (cursor.low[i] >> 128) + (spot >> 128) * tail + (bottom >> 128);
        bottom &= mask;
        uint256 debit = (uint256(first.high[i]) << 128) + (first.low[i] >> 128);
        if (bottom < (first.low[i] & mask)) {
            ++debit;
            bottom += 1 << 128;
        }
        if (top < debit) return 0;
        top -= debit;
        bottom -= first.low[i] & mask;
        if (top / dt > mask) return 0;
        return ((top / dt) << 128) + (((top % dt) << 128) + bottom) / dt;
    }

    function read(
        Sample[] memory rows,
        Sample memory cursor,
        uint128[2] memory reserves,
        uint128[2] memory check,
        bool zeroForOne,
        uint64 end
    ) internal pure returns (ObservationResult memory r) {
        if (rows.length == 0 || cursor.time > end) return invalid(1);
        uint256 index = rows.length;
        while (index > 0 && uint256(rows[index - 1].time) + 1800 > end) --index;
        if (index == 0) return invalid(3);
        Sample memory first = rows[index - 1];
        if (end - first.time > 2700) return invalid(3);
        uint256 n = rows.length;
        if (rows[n - 1].time == end) --n;
        if (n < index + 2) return invalid(1);
        if (rows[n - 1].time > cursor.time || first.time > cursor.time) return invalid(1);
        if (end - rows[n - 1].time > 900) return invalid(4);
        if (first.epoch != cursor.epoch || rows[n - 1].epoch != cursor.epoch) return invalid(2);
        return evaluate(first, cursor, reserves, check, zeroForOne, end);
    }

    function evaluate(
        Sample memory first,
        Sample memory cursor,
        uint128[2] memory reserves,
        uint128[2] memory check,
        bool zeroForOne,
        uint64 end
    ) internal pure returns (ObservationResult memory r) {
        if (reserves[0] == 0 || reserves[1] == 0) return invalid(5);
        for (uint256 i; i < 2; ++i) {
            uint256 accrued = (uint256(reserves[1 - i]) << 128) / reserves[i];
            uint256 spot = (uint256(check[1 - i]) << 128) / check[i];
            uint256 avg = average(first, cursor, i, accrued, end);
            if (avg == 0) return invalid(7);
            if ((spot > avg ? spot - avg : avg - spot) > avg / 100) return invalid(6);
            if (zeroForOne == (i == 0)) r.rawRatioX128 = avg;
        }
        r.start = first.time;
        r.end = end;
        r.valid = true;
    }

    function invalid(uint8 reason) internal pure returns (ObservationResult memory) {
        return ObservationResult(false, reason, 0, 0, 0);
    }
}
