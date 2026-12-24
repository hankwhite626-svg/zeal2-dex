// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    IPoolManager,
    IPriceOracle,
    Hints,
    ObservationResult,
    Outcome,
    Witness,
    Hop
} from "../interfaces/ZEAL2Interfaces.sol";
import {Opening} from "../libraries/Opening.sol";
import {PoolMath} from "../libraries/PoolMath.sol";
import {Admission} from "../libraries/Admission.sol";
import {WorkCost} from "../libraries/WorkCost.sol";

import {WorkData} from "../interfaces/ZEAL2Interfaces.sol";
import {Work} from "../libraries/Work.sol";
import {PaidInventory} from "./PaidInventory.sol";

contract POLManager is PaidInventory {
    event Metered(bytes32 indexed operation, uint256 spent, uint256 units);
    IPoolManager private immutable manager;
    bytes32 private transient publicContext;
    bool private transient running;

    constructor(IPoolManager home) {
        manager = home;
    }

    function price(IPriceOracle oracle, bytes32 id) private view returns (uint256) {
        // Both permanent core pools remain at their activation epoch.
        if (address(oracle).code.length == 0) return 0;
        try oracle.consult(id, 1, false, 1800) returns (ObservationResult memory r) {
            if (r.valid && r.reason == 0 && r.end == block.timestamp && r.start < r.end) return r.rawRatioX128;
        } catch {}
        return 0;
    }

    function validate(Hints calldata hints) private view {
        if (msg.data.length > 4096) revert InvalidWitness();
        if (hints.assets.length != 0 || hints.routes.length != 0) {
            address feed = config().feed;
            IPriceOracle(feed).validate(hints);
        }
    }

    // Only values used by the current read or turn. Never retained across calls.
    struct Config {
        address feed;
        address igra;
        address zeal;
        bool active;
        bytes32 anchor;
        uint64 last;
    }

    function config() private view returns (Config memory c) {
        (, c.feed, c.igra, c.zeal, c.active, c.anchor,,,,,,,,, c.last) = manager.protocolConfig();
    }

    function eligibility(Config memory c, uint256[3] memory caps, uint256 budget)
        private view returns (uint256 value, uint256[3] memory selected, uint256[3] memory live)
    {
        address feed = c.feed;
        address igra = c.igra;
        address zeal = c.zeal;
        if (!c.active) return (0, selected, live);
        live = [manager.unbatched(address(0)), manager.unbatched(igra), manager.unbatched(zeal)];
        uint256 anchor;
        uint256 bridge;
        if (
            ((caps[1] != 0 && live[1] != 0) || cells[igra].processing != 0 || cells[igra].ready != 0)
                && feed.code.length != 0
        ) {
            try IPriceOracle(feed).allocation() returns (uint256 aPrice, uint256 bPrice, uint128[6] memory) {
                anchor = aPrice;
                bridge = bPrice;
            } catch {}
        } else if ((caps[2] != 0 && live[2] != 0) || cells[zeal].processing != 0 || cells[zeal].ready != 0) {
            anchor = price(IPriceOracle(feed), c.anchor);
        }
        (value, selected) = Opening.evaluate(caps, live, anchor, bridge);
        if (value < 2000 ether && (selected[0] | selected[1] | selected[2]) != 0) {
            address[3] memory assets = [address(0), igra, zeal];
            uint256[3] memory combined;
            for (uint256 i; i < 3; ++i) {
                Cell storage cell = cells[assets[i]];
                combined[i] = selected[i] + cell.processing + cell.ready;
            }
            (value,) = Opening.evaluate(combined, combined, anchor, bridge);
        }
        if (budget != 0) value = confirmed(IPriceOracle(feed), value, budget);
    }

    // Reservations never count towards new work. Price evidence is required at assignment.
    function pairable(uint256[3] memory fresh, address[4] memory assets) private view returns (bool) {
        if ((fresh[0] | fresh[1] | fresh[2]) == 0) return false;
        for (uint256 i; i < 3; ++i) {
            Cell storage c = cells[assets[i]];
            if (fresh[i == 0 ? 0 : 3 - i] == 0 && c.processing == 0 && c.ready == 0) return false;
        }
        return true;
    }

    function preview(Hints calldata hints) external view returns (uint256 eligibleBase, bool canOpen, uint8 reason) {
        validate(hints);
        Config memory c = config();
        if (!c.active) return (0, false, 9);
        uint256 m = type(uint256).max;
        uint256[3] memory live;
        (eligibleBase,, live) = eligibility(c, [m, m, m], hints.routes.length == 0 ? 10 : 6);
        address[4] memory a = [address(0), c.zeal, c.igra, c.zeal];
        (uint256 free,) = manager.gasReserve();
        canOpen = eligibleBase >= 2000 ether || (free < WorkCost.PURCHASE && eligibleBase != 0)
            || pairable(live, a);
        reason = canOpen ? 0 : 8;
    }

    function processPOL() external returns (Outcome) {
        Hints memory empty;
        return request(keccak256(abi.encode(msg.sender, empty)));
    }

    function processPOLWithHints(Hints calldata hints) external returns (Outcome) {
        validate(hints);
        for (uint256 i; i < hints.routes.length; i++) {
            hintsUsed += hints.routes[i].length;
        }
        Outcome outcome = request(keccak256(abi.encode(msg.sender, hints)));
        hintsUsed = 0;
        return outcome;
    }

    function request(bytes32 context) private returns (Outcome result) {
        if (running || publicContext != 0 || context == 0) revert BadPhase();
        publicContext = context;
        result = manager.startPublic(msg.sender, context);
        publicContext = 0;
    }

    function runBounded(Witness calldata proof) external returns (Outcome result) {
        if (msg.sender != address(manager) || running) revert Denied();
        running = true;
        bool direct = publicContext != 0;
        if (direct && publicContext != proof.context) revert InvalidWitness();
        uint8 purpose = direct ? 3 : 2;
        bytes32 ticket = keccak256(
            abi.encode(block.chainid, msg.sender, address(this), purpose, proof, bytes32("ZEAL2/06/WITNESS/03"))
        );
        uint8 turn = rotation;
        rotation = (turn + 1) % 8;
        // Keep rotation live even if a cold oracle read or a reservation runs out of gas.
        result = Outcome.Deferred;
        if (gasleft() > 24000) {
            try this.advance{gas: gasleft() - WorkCost.RETURN_RESERVE}(proof, ticket, direct ? 40 : 30, turn) returns (
                Outcome status
            ) {
                result = status;
            } catch {}
        }
        running = false;
    }

    function advance(Witness calldata w, bytes32 ticket, uint8 kind, uint8 turn) external returns (Outcome) {
        if (msg.sender != address(this) || !running) revert Denied();
        uint256 entry = gasleft();
        (uint256 free,) = manager.gasReserve();
        if (free <= WorkCost.DIRECT) {
            Cell storage native = cells[address(0)];
            uint256 available = w.opening[0] >= PoolMath.D ? 0 : native.processing + native.ready;
            if (w.opening[0] >= PoolMath.D || available >= PoolMath.D) {
                bytes32 op = begin(w, kind + 3);
                uint256 paid = manager.refill(ticket, available);
                if (available != 0) {
                    spendStock(op, address(0), paid * PoolMath.D);
                }
                emit JobResult(op, w.actor, kind + 3, Outcome.Complete);
                return Outcome.Complete;
            }
        }
        // The sender-paid profile excludes delegated and nested senders.
        bool deferValuation;
        if (turn >= 3) {
            uint8 action = turn - 3;
            Config memory configNow = config();
            address feed = configNow.feed;
            address igra = configNow.igra;
            address zeal = configNow.zeal;
            uint64 last = configNow.last;
            if (action >= 3) {
                if (free < WorkCost.PURCHASE) return Outcome.Deferred;
                if (action == 3) {
                    IPriceOracle(feed).discover(10 - hintsUsed);
                    return Outcome.Deferred;
                }
                if (!WorkCost.due(last) || !WorkCost.direct(w.actor) || free < WorkCost.forecast()) return Outcome.Deferred;
                (WorkData.Request memory sale,) = IPriceOracle(feed).reprice(10 - hintsUsed);
                if (sale.useful == 0) return Outcome.Deferred;
                bytes32 id = begin(w, kind + 7);
                WorkData.Receipt memory r = manager.settle(ticket, id, sale);
                // Exact final units bind settlement to the pre-trade valuation and its output floor.
                if (r.output != sale.minimum || r.top != 0) revert BadPayment();
                credit(id, sale.output, r.output * PoolMath.D);
                emit Converted(id, sale.input, sale.output, sale.amount, r.output);
                return paidResult(id, w.actor, kind + 7, entry, r.units);
            }
            bool ready = action < 2
                ? locked[action * 2] != 0 && locked[action * 2 + 1] != 0
                    && block.timestamp >= (action == 0 ? maturityA : maturityB)
                : WorkCost.due(last)
                    && (cells[address(0)].processing | cells[igra].processing | cells[zeal].processing
                                | cells[address(0)].ready | cells[igra].ready | cells[zeal].ready) != 0;
            if (ready) {
                // A funded job owns its turn. Do not retry a valuation on the same
                // automatic conversion slot if the job cannot be paid. The first
                // three turns still service admission and direct pairing.
                bool funded = WorkCost.direct(w.actor) && free >= WorkCost.forecast();
                deferValuation = !funded && kind == 30 && action == 2;
                if (funded) {
                    if (
                        action == 2 && free < WorkCost.PURCHASE
                            && !WorkCost.affordable(WorkCost.forecast(), WorkCost.TARGET - free)
                    ) {
                        return Outcome.Deferred;
                    }
                    Work.Market memory m;
                    m.asset = [address(0), igra, zeal];
                    bytes32 workId = begin(w, kind + 4 + action);
                    WorkData.Receipt memory receipt =
                        perform(ticket, workId, manager, m, IPriceOracle(feed), action, free, last);
                    return paidResult(workId, w.actor, kind + 4 + action, entry, receipt.units);
                }
            }
        }
        turn %= 3;
        // Each class has a dedicated first turn. Never advance twice on one ticket.
        address[4] memory assets = [address(0), w.candidates[2], w.candidates[1], w.candidates[2]];
        bytes32 job = operation(w, kind + 1);
        for (uint256 i; i < 3; ++i) {
            if (turn == 0) {
                uint256[3] memory amounts = w.opening;
                bool direct = pairable(amounts, assets);
                uint256 eligible;
                if (!direct && !deferValuation && (amounts[0] != 0 || amounts[1] != 0 || amounts[2] != 0)) {
                    (eligible, amounts,) = eligibility(config(), amounts, free < WorkCost.PURCHASE ? 0 : 10 - hintsUsed);
                }
                if (direct || eligible >= 2000 ether || (free < WorkCost.PURCHASE && eligible != 0)) {
                    bytes32 op = begin(w, kind);
                    manager.commitIncome(ticket, amounts);
                    for (uint256 j; j < 3; ++j) {
                        address token = w.candidates[j];
                        if (direct) {
                            Cell storage c = cells[token];
                            if (amounts[j] != 0 || c.processing != 0) {
                                c.ready += amounts[j] + c.processing;
                                if (c.processing != 0) c.processing = 0;
                                report(op, token);
                            }
                        } else if (amounts[j] != 0) {
                            credit(op, token, amounts[j]);
                        }
                    }
                    emit JobResult(op, w.actor, kind, Outcome.Complete);
                    return Outcome.Complete;
                }
            } else if (turn == 1
                    ? prepare(job, assets, kind + 1)
                    : free >= WorkCost.forecast() && allocate(job, assets, kind + 1)) {
                emit JobResult(job, w.actor, kind + 1, Outcome.Complete);
                return Outcome.Complete;
            }
            turn = (turn + 1) % 3;
        }
        return Outcome.Deferred;
    }

    function paidResult(bytes32 op, address actor, uint8 kind, uint256 entry, uint256 units)
        private returns (Outcome)
    {
        uint256 spent = entry - gasleft();
        WorkCost.check(spent, units);
        emit Metered(op, spent, units);
        emit JobResult(op, actor, kind, Outcome.Complete);
        return Outcome.Complete;
    }

    function operation(Witness calldata w, uint8 kind) private pure returns (bytes32) {
        return keccak256(abi.encode(w.context, w.routeSeq, kind));
    }

    function begin(Witness calldata w, uint8 kind) private returns (bytes32 op) {
        op = operation(w, kind);
        emit GroupOpen(op, kind);
    }

    function allocate(bytes32 op, address[4] memory assets, uint8 kind) private returns (bool) {
        if (cells[address(0)].ready == 0 || cells[assets[1]].ready == 0 || cells[assets[2]].ready == 0) return false;
        address feed = config().feed;
        (uint256 anchor, uint256 bridge, uint128[6] memory p) = IPriceOracle(feed).allocation();
        if (anchor == 0 || bridge == 0) return false;
        Admission.Pair[2] memory cores;
        for (uint256 i; i < 2; ++i) {
            cores[i] = Admission.Pair(p[3 * i], p[3 * i + 1], p[3 * i + 2], WorkCost.forecast());
        }
        return reserve(op, assets, kind, cores, anchor, bridge);
    }
}
