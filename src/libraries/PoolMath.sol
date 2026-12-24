// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ILog} from "../interfaces/ZEAL2Interfaces.sol";

library PoolMath {
    uint256 internal constant D = 250000;
    uint256 internal constant M = type(uint128).max;

    struct Fees {
        uint256 lp;
        uint256 pol;
        uint256 pll;
        uint256 ui;
    }

    struct Mint {
        uint256 shares;
        uint256 x;
        uint256 y;
    }

    function scaled(uint256 base) internal pure returns (uint256) {
        return base > type(uint256).max / D ? type(uint256).max : base * D;
    }

    function ceilDiv(uint256 a, uint256 b) internal pure returns (uint256) {
        return a == 0 ? 0 : (a - 1) / b + 1;
    }

    function checkFee(uint256 f) internal pure {
        if (f != 20 && f != 50 && f != 100) revert ILog.InvalidKey();
    }

    function fees(uint256 a, uint256 f, bool ui) internal pure returns (Fees memory) {
        checkFee(f);
        if (a > M / D) revert ILog.Capacity();
        // Every supported fee tier is even. One unit is exactly 2% of the fee in ticks.
        uint256 z = a * (f / 2);
        return Fees(45 * z, 3 * z, ui ? z : 2 * z, ui ? z : 0);
    }

    // Check the closing reserve before multiplying the net input by y.
    function settled(uint256 x, uint256 a, uint256 f) internal pure returns (uint256 r) {
        checkFee(f);
        if (a == 0 || x == 0) revert ILog.LimitViolation();
        if (x > M || a > M / D) revert ILog.Capacity();
        r = x + a * (D - 5 * (f / 2));
        if (r > M) revert ILog.Capacity();
    }

    function exactIn(uint256 x, uint256 y, uint256 a, uint256 f) internal pure returns (uint256 b) {
        settled(x, a, f);
        if (y > M) revert ILog.Capacity();
        uint256 net = a * (D - 25 * f);
        b = y * net / (x + net) / D;
        if (b == 0) revert ILog.LimitViolation();
    }

    function exactOut(uint256 x, uint256 y, uint256 b, uint256 f) internal pure returns (uint256 a) {
        checkFee(f);
        if (x > M || y > M) revert ILog.Capacity();
        if (y == 0 || b == 0 || b > (y - 1) / D) revert ILog.LimitViolation();
        uint256 out = b * D;
        a = ceilDiv(x * out, (y - out) * (D - 25 * f));
        settled(x, a, f);
    }

    function seed(uint256 a, uint256 b) internal pure returns (uint256 lo) {
        if (a == 0 || b == 0) revert ILog.ZeroShares();
        if (a > M / D || b > M / D) revert ILog.Capacity();
        uint256 n = a * b;
        uint256 hi = (a > b ? a : b) + 1;
        while (lo + 1 < hi) {
            uint256 mid = (lo + hi) / 2;
            if (mid * mid <= n) lo = mid;
            else hi = mid;
        }
    }

    // Larger budgets cannot constrain a feasible mint. A bound at 2M
    // already demands more than all available reserve capacity on that leg.
    function affordable(uint256 p, uint256 r, uint256 s, uint256 t) private pure returns (uint256) {
        if (p > 2 * M) p = 2 * M;
        return (p - p % t) * s / r;
    }

    // Zero denotes no mint. User entry points must reject it.
    function mint(uint256 x, uint256 y, uint256 s, uint256 p, uint256 q, bool whole)
        internal
        pure
        returns (Mint memory v)
    {
        if (x == 0 || y == 0 || s == 0 || x > M || y > M || s > M / D) revert ILog.Capacity();
        uint256 t = whole ? D : 1;
        uint256 l = affordable(p, x, s, t);
        uint256 r = affordable(q, y, s, t);
        uint256 m = l < r ? l : r;
        if (m == 0 || m > M / D - s) return v;
        uint256 cx = ceilDiv(m * x, s * t) * t;
        uint256 cy = ceilDiv(m * y, s * t) * t;
        if (cx > M - x || cy > M - y) return v;
        return Mint(m, cx, cy);
    }

    // Called only for a successful mint. Rounding excess is below s*D.
    function excessPpm(uint256 c, uint256 r, uint256 s, uint256 m) internal pure returns (uint256) {
        uint256 paid = c * s;
        return ceilDiv((paid - m * r) * 1000000, paid);
    }

    function payout(uint256 r, uint256 s, uint256 m) internal pure returns (uint256) {
        if (m == 0 || m > s) revert ILog.ZeroShares();
        if (r > M || s > M / D) revert ILog.Capacity();
        return r * m / (s * D);
    }

    function feeTag(uint256 tag, uint256 g) internal pure returns (uint256 units, uint256 next) {
        if (tag >= D || g > M) revert ILog.Capacity();
        units = g > tag ? ceilDiv(g - tag, D) : 0;
        next = tag + units * D - g;
    }

    function depositTag(uint256 tag, uint256 debit) internal pure returns (uint256 units, uint256 next) {
        if (tag >= D || debit > M) revert ILog.Capacity();
        return ((tag + debit) / D, (tag + debit) % D);
    }
}
