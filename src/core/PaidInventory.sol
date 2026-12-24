// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkData, ISettlement} from "../interfaces/ZEAL2Interfaces.sol";
import {WorkCost} from "../libraries/WorkCost.sol";
import {Inventory} from "./Inventory.sol";
import {Work} from "../libraries/Work.sol";
import {PoolMath as P} from "../libraries/PoolMath.sol";
import {Admission} from "../libraries/Admission.sol";
import {IPriceOracle, IPoolManager, IIndependentPool, ObservationResult, Pool} from "../interfaces/ZEAL2Interfaces.sol";

/// @dev No arbitrary paths, destinations or transfers. Uses both permanent markets only.
abstract contract PaidInventory is Inventory {
    uint256 internal transient hintsUsed;

    // The oracle returns a fresh aggregate including core inventory. Never add it twice.
    function confirmed(IPriceOracle feed, uint256 core, uint256 budget) internal view returns (uint256) {
        if (core < 2000 ether && address(feed).code.length != 0) {
            try feed.reprice(budget) returns (WorkData.Request memory, uint256 lower) {
                if (lower > core) return lower;
            } catch {}
        }
        return core;
    }

    function frozen(Work.Market memory m, uint256[3] memory balance) private pure returns (uint256[3] memory demand) {
        uint256 half = (balance[0] + value(balance[1], balance[2], m.anchor, m.bridge, false, false)) / 2;
        if (half > type(uint128).max) revert Capacity();
        for (uint256 i; i < 2; ++i) {
            uint128 x = m.pair[i * 3];
            uint128 y = m.pair[i * 3 + 1];
            uint256 total = value(x, y, m.anchor, m.bridge, i == 0, true);
            demand[i] = x * half / total;
            demand[2] += y * half / total;
        }
    }

    function better(WorkData.Request memory r, WorkData.Request memory best, address z) private pure returns (bool) {
        if (r.useful != best.useful) return r.useful > best.useful;
        if (r.useful == 0) return false;
        bool short = r.input == z || r.output == z;
        if (short != (best.input == z || best.output == z)) return short;
        address x = r.input == z ? r.output : r.input;
        address y = best.input == z ? best.output : best.input;
        bytes32 k = keccak256(abi.encode(x < z ? x : z, x < z ? z : x, uint16(50)));
        bytes32 b = keccak256(abi.encode(y < z ? y : z, y < z ? z : y, uint16(50)));
        return k < b;
    }

    function choose(Work.Market memory m, IPriceOracle feed, uint256 freeBase, uint64 last)
        internal
        view
        returns (WorkData.Request memory best)
    {
        if (m.anchor == 0 || !WorkCost.due(last)) return best;
        uint256[3] memory balance;
        for (uint256 i; i < 3; ++i) {
            Cell storage c = cells[m.asset[i]];
            balance[i] = c.processing + c.ready;
        }
        if (m.bridge == 0 && (freeBase >= WorkCost.PURCHASE || balance[1] != 0)) return best;
        if (freeBase <= WorkCost.DIRECT && balance[0] >= P.D) return best;
        // Neither reserves nor previously minted shares contribute to this fresh decision.
        if (
            freeBase >= WorkCost.PURCHASE
                && confirmed(feed, (balance[0] + value(balance[1], balance[2], m.anchor, m.bridge, false, false)) / P.D, 10 - hintsUsed) < 2000 ether
        ) {
            return best;
        }
        if (balance[0] != 0 && balance[1] != 0 && balance[2] != 0) {
            Admission.Pair[2] memory cores;
            for (uint256 i; i < 2; ++i) {
                cores[i] = Admission.Pair(m.pair[3 * i], m.pair[3 * i + 1], m.pair[3 * i + 2], WorkCost.forecast());
            }
            if (Admission.passes(cores, proposal(balance, cores, m.anchor, m.bridge), m.anchor, m.bridge)) return best;
        }
        if (freeBase < WorkCost.PURCHASE) {
            for (uint256 i = 1; i < 3; ++i) {
                WorkData.Request memory r = Work.candidate(m, feed, i, 0, balance[i] / P.D, WorkCost.TARGET - freeBase);
                if (better(r, best, m.asset[2])) best = r;
            }
            return best;
        }
        uint256[3] memory demand = frozen(m, balance);
        for (uint256 i; i < 3; ++i) {
            if (balance[i] <= demand[i]) continue;
            for (uint256 j; j < 3; ++j) {
                if (balance[j] >= demand[j]) continue;
                WorkData.Request memory r =
                    Work.candidate(m, feed, i, j, (balance[i] - demand[i]) / P.D, (demand[j] - balance[j]) / P.D);
                if (better(r, best, m.asset[2])) best = r;
            }
        }
    }

    function perform(
        bytes32 ticket,
        bytes32 op,
        ISettlement home,
        Work.Market memory m,
        IPriceOracle feed,
        uint8 kind,
        uint256 freeBase,
        uint64 last
    ) internal returns (WorkData.Receipt memory receipt) {
        if (kind < 2) {
            if (
                block.timestamp < (kind == 0 ? maturityA : maturityB) || locked[2 * kind] == 0
                    || locked[2 * kind + 1] == 0
            ) revert NoProgress();
        } else if (kind != 2 || !WorkCost.due(last)) {
            revert NoProgress();
        }
        Cell storage igra = cells[m.asset[1]];
        // With no committed IGRA a reserve purchase only needs the native pair.
        bool zealOnly = kind == 2 && freeBase < WorkCost.PURCHASE && (igra.processing | igra.ready) == 0;
        if (kind == 0 || zealOnly) {
            IPoolManager manager = IPoolManager(address(home));
            bytes32 id = manager.poolId(address(0), m.asset[2], 50);
            ObservationResult memory price = feed.consult(id, 1, false, 1800);
            if (!price.valid || price.reason != 0 || price.end != block.timestamp) revert UnsafePrice();
            Pool memory p = IIndependentPool(manager.poolAddress(id)).account(address(0)).state;
            if (p.status != 1 || p.epoch != 1) revert UnsafePrice();
            m.anchor = price.rawRatioX128;
            m.pair[0] = p.reserves[0];
            m.pair[1] = p.reserves[1];
            m.pair[2] = p.supply;
        } else {
            (m.anchor, m.bridge, m.pair) = feed.allocation();
            if (m.bridge == 0) revert UnsafePrice();
        }
        if (m.anchor == 0) revert UnsafePrice();
        if (kind == 2) {
            // If ZEAL alone cannot fund a purchase, IGRA is indispensable.
            // Fail before route validation. Settlement still checks every balance.
            if (freeBase < WorkCost.PURCHASE) {
                Cell storage z = cells[m.asset[2]];
                Cell storage x = cells[m.asset[1]];
                if (
                    x.processing + x.ready >= P.D
                        && !WorkCost.affordable(
                            WorkCost.forecast(), Work.nativeValue(m, 2, (z.processing + z.ready) / P.D)
                        )
                ) {
                    (,,, bool covered) = IPoolManager(address(home)).custody(m.asset[1]);
                    if (!covered) revert BadPayment();
                }
            }
            WorkData.Request memory job = choose(m, feed, freeBase, last);
            if (job.useful == 0) revert NoProgress();
            receipt = home.settle(ticket, op, job);
            if (receipt.output != job.minimum || receipt.top != (freeBase < WorkCost.PURCHASE ? receipt.output : 0)) {
                revert BadPayment();
            }
            spendStock(op, job.input, job.amount * P.D);
            credit(op, job.output, (receipt.output - receipt.top) * P.D);
            emit Converted(op, job.input, job.output, job.amount, receipt.output);
        } else {
            uint256 i = kind * 3;
            Admission.Pair memory pair = Admission.Pair(m.pair[i], m.pair[i + 1], m.pair[i + 2], 0);
            uint256 left = locked[2 * kind];
            uint256 right = locked[2 * kind + 1];
            P.Mint memory q = P.mint(pair.x, pair.zeal, pair.supply, left, right, false);
            if (q.shares == 0) revert NoProgress();
            WorkData.Request memory job;
            job.kind = kind;
            bool reverse = m.asset[kind] > m.asset[2];
            job.budget = reverse ? [q.y, q.x] : [q.x, q.y];
            job.useful = value(q.x, q.y, m.anchor, m.bridge, kind == 0, false) / P.D;
            receipt = home.settle(ticket, op, job);
            if (receipt.output != q.shares || receipt.top != 0) revert BadPayment();
            uint256[2] memory actual = receipt.costs;
            if (reverse) actual = [actual[1], actual[0]];
            debit(op, kind, pair, uint128(receipt.output), actual);
        }
    }
}
