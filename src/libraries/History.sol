// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {Sample, ILog} from "../interfaces/ZEAL2Interfaces.sol";

library History {
    uint32 internal constant N = 32;

    struct Ring {
        Sample cursor;
        uint32 next;
        uint32 count;
        Sample[32] samples;
    }

    function write(Ring storage r, bytes32 id) private {
        r.samples[r.next] = r.cursor;
        emit ILog.SampleWritten(id, r.next, r.cursor);
        r.next = (r.next + 1) % N;
        if (r.count < N) ++r.count;
    }

    function reset(Ring storage r, bytes32 id, uint64 epoch) internal {
        if (block.timestamp > type(uint64).max) revert ILog.Capacity();
        delete r.cursor;
        r.cursor.epoch = epoch;
        r.cursor.time = uint64(block.timestamp);
        r.next = 0;
        r.count = 0;
        write(r, id);
    }

    function accrue(Ring storage r, bytes32 id, uint128[2] memory reserves) internal {
        if (block.timestamp > type(uint64).max || block.timestamp < r.cursor.time) revert ILog.Capacity();
        uint256 dt = block.timestamp - r.cursor.time;
        if (dt == 0) return;
        for (uint256 i; i < 2; i++) {
            uint256 price = (uint256(reserves[1 - i]) << 128) / reserves[i];
            uint256 high;
            uint256 low;
            assembly ("memory-safe") {
                let mm := mulmod(price, dt, not(0))
                low := mul(price, dt)
                high := sub(sub(mm, low), lt(mm, low))
            }
            uint256 old = r.cursor.low[i];
            unchecked {
                low += old;
            }
            if (low < old) ++high;
            high += r.cursor.high[i];
            if (high > type(uint64).max) revert ILog.Capacity();
            r.cursor.low[i] = low;
            r.cursor.high[i] = uint64(high);
        }
        r.cursor.time = uint64(block.timestamp);
        if (block.timestamp - r.samples[(r.next + N - 1) % N].time >= 60) write(r, id);
    }

    function page(Ring storage r, uint32 offset, uint32 size)
        internal
        view
        returns (Sample[] memory rows, uint32 next, bool more)
    {
        if (size == 0 || size > N) revert ILog.InvalidPage();
        uint32 left = offset >= r.count ? 0 : r.count - offset;
        uint32 n = left < size ? left : size;
        rows = new Sample[](n);
        for (uint32 i; i < n; i++) {
            rows[i] = r.samples[(r.next + N - r.count + offset + i) % N];
        }
        return (rows, offset + n, left > n);
    }
}
