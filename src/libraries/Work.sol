// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkData, Hop, IPriceOracle, ILog} from "../interfaces/ZEAL2Interfaces.sol";
import {WorkCost} from "./WorkCost.sol";
import {Ratio} from "./Ratio.sol";
import {PoolMath as P} from "./PoolMath.sol";

/// @dev Canonical markets only. Indices are native, IGRA and ZEAL.
library Work {
    uint256 constant Q = 1 << 128;

    struct Market {
        uint256 anchor;
        uint256 bridge;
        uint128[6] pair;
        address[3] asset;
    }

    function route(address input, address output, address zeal) internal pure returns (Hop[] memory path) {
        if (input == output) revert ILog.InvalidRoute();
        bool direct = input == zeal || output == zeal;
        path = new Hop[](direct ? 1 : 2);
        path[0] = Hop(input, direct ? output : zeal, 50, 1);
        if (!direct) path[1] = Hop(zeal, output, 50, 1);
    }

    function nativeValue(Market memory m, uint256 i, uint256 amount) internal pure returns (uint256) {
        if (i == 0) return amount;
        (bool ok, uint256 n) = Ratio.scale(amount, i == 1 ? m.bridge : Q, m.anchor, 1, false);
        if (!ok) revert ILog.Capacity();
        return n;
    }

    // Reserve inputs are ticks, output ceiling and result are whole base units.
    function limit(uint256 x, uint256 y, uint256 ceiling, uint256 impact) internal pure returns (uint256 n) {
        if (x == 0 || y == 0) return 0;
        n = 10000 * x * impact / (P.D * 9950 * (10000 - impact));
        uint256 cap = (type(uint128).max - x) / (P.D - 250);
        if (n > cap) n = cap;
        if (ceiling < y / P.D && y > P.D * (ceiling + 1)) {
            cap = (10000 * x * (ceiling + 1) - 1) / (9950 * (y - P.D * (ceiling + 1)));
            if (n > cap) n = cap;
        }
    }

    function quote(Market memory m, uint256 i, uint256 j, uint256 amount) internal pure returns (uint256) {
        if (i == 2) return P.exactIn(m.pair[j * 3 + 1], m.pair[j * 3], amount, 50);
        uint256 out = P.exactIn(m.pair[i * 3], m.pair[i * 3 + 1], amount, 50);
        return j == 2 ? out : P.exactIn(m.pair[j * 3 + 1], m.pair[j * 3], out, 50);
    }

    function candidate(Market memory m, IPriceOracle feed, uint256 i, uint256 j, uint256 available, uint256 need)
        internal
        view
        returns (WorkData.Request memory r)
    {
        if (available == 0 || need == 0 || i == j) return r;
        uint256 impact = i == 2 || j == 2 ? 50 : 25;
        uint256 cap = need;
        if (j != 2) cap = limit(m.pair[3 * j + 1], m.pair[3 * j], cap, impact);
        if (i != 2) cap = limit(m.pair[3 * i], m.pair[3 * i + 1], cap, impact);
        if (cap > available) cap = available;
        Hop[] memory path = route(m.asset[i], m.asset[j], m.asset[2]);
        for (uint256 k; k < 4 && cap != 0; ++k) {
            // Useful progress cannot exceed input value, and retries only shrink it.
            uint256 spent = nativeValue(m, i, cap);
            if (spent / 100 < WorkCost.forecast()) return r;
            (bool ok, uint256 safe, uint256 floor,) = feed.checkRoute(path, cap);
            if (ok && safe >= cap && floor > 0) {
                uint256 out = quote(m, i, j, cap);
                if (out >= floor && out <= need) {
                    uint256 progress = nativeValue(m, j, out);
                    r.useful = spent < progress ? spent : progress;
                    r.kind = 2;
                    r.input = m.asset[i];
                    r.output = m.asset[j];
                    r.amount = cap;
                    r.minimum = out;
                    return r;
                }
            }
            cap /= 2;
        }
    }
}
