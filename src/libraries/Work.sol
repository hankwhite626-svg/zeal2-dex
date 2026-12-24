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

    function pack(Hop memory h) internal pure returns (uint256) {
        return uint256(h.feeBps) | uint256(h.epoch) << 16 | uint256(uint160(h.assetOut)) << 80;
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
    function limit(uint256 x, uint256 y, uint256 ceiling, uint256 fee) internal pure returns (uint256 n) {
        if (x == 0 || y == 0) return 0;
        n = (type(uint128).max - x) / (P.D - 5 * (fee / 2));
        uint256 cap;
        if (ceiling < y / P.D && y > P.D * (ceiling + 1)) {
            cap = (10000 * x * (ceiling + 1) - 1) / ((10000 - fee) * (y - P.D * (ceiling + 1)));
            if (n > cap) n = cap;
        }
    }

    function candidate(Market memory m, IPriceOracle feed, uint256 i, uint256 j, uint256 available, uint256 need)
        internal
        view
        returns (WorkData.Request memory r)
    {
        if (available == 0 || need == 0 || i == j) return r;

        uint256 cap = need;
        if (j != 2) cap = limit(m.pair[3 * j + 1], m.pair[3 * j], cap, 50);
        if (i != 2) cap = limit(m.pair[3 * i], m.pair[3 * i + 1], cap, 50);
        if (cap > available) cap = available;
        Hop[] memory path = route(m.asset[i], m.asset[j], m.asset[2]);
        if (cap == 0) return r;
        uint256 spent = nativeValue(m, i, cap);
        if (!WorkCost.affordable(WorkCost.forecast(), spent)) return r;
        (bool ok,, uint256 out,) = feed.checkRoute(path, cap);
        if (!ok || out == 0 || out > need) return r;
        uint256 basis = WorkCost.basis(spent, nativeValue(m, j, out));
        if (!WorkCost.affordable(WorkCost.forecast(), basis)) return r;
        r.useful = basis;
        r.kind = 2;
        r.input = m.asset[i];
        r.output = m.asset[j];
        r.amount = cap;
        r.minimum = out;
        r.budget[0] = pack(path[0]);
        if (path.length == 2) r.budget[1] = pack(path[1]);
    }
}
