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

    function legs() internal view override returns (address[4] memory) {
        (,, address igra, address zeal,,,,,,,,,,,) = manager.protocolConfig();
        return [address(0), zeal, igra, zeal];
    }

    function price(IPriceOracle oracle, bytes32 id, bool direction) private view returns (uint256) {
        // Both permanent core pools remain at their activation epoch.
        if (address(oracle).code.length == 0) return 0;
        try oracle.consult(id, 1, direction, 1800) returns (ObservationResult memory r) {
            if (r.valid && r.reason == 0 && r.end == block.timestamp && r.start < r.end) return r.rawRatioX128;
        } catch {}
        return 0;
    }

    function validate(Hints calldata hints) private view {
        if (msg.data.length > 4096 || hints.assets.length > 10 || hints.routes.length > 2) {
            revert InvalidWitness();
        }
        address[4] memory assets = legs();
        address previous;
        for (uint256 i; i < hints.assets.length; ++i) {
            address x = hints.assets[i];
            if (x <= previous || x == assets[1] || x == assets[2]) revert InvalidWitness();
            previous = x;
        }
        for (uint256 i; i < hints.routes.length; ++i) {
            Hop[] calldata path = hints.routes[i];
            if (path.length == 0 || path.length > 2 || path[0].assetIn == path[path.length - 1].assetOut) {
                revert InvalidRoute();
            }
            for (uint256 j; j < path.length; ++j) {
                Hop calldata h = path[j];
                if (h.assetIn == h.assetOut || h.epoch == 0 || (j != 0 && path[j - 1].assetOut != h.assetIn)) {
                    revert InvalidRoute();
                }
                if (manager.poolAddress(manager.poolId(h.assetIn, h.assetOut, h.feeBps)) == address(0)) {
                    revert InvalidRoute();
                }
            }
        }
    }

    function eligibility(uint256[3] memory caps) private view returns (uint256 value, uint256[3] memory selected) {
        (, address feed, address igra, address zeal, bool active, bytes32 a,,,,,,,,,) = manager.protocolConfig();
        if (!active) return (0, selected);
        uint256[3] memory live = [manager.unbatched(address(0)), manager.unbatched(igra), manager.unbatched(zeal)];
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
            anchor = price(IPriceOracle(feed), a, false);
        }
        (value, selected) = Opening.evaluate(caps, live, anchor, bridge);
        if (value < 2000 ether && (selected[0] | selected[1] | selected[2]) != 0) {
            address[3] memory assets = [address(0), igra, zeal];
            uint256[3] memory combined;
            for (uint256 i; i < 3; ++i) {
                Cell storage c = cells[assets[i]];
                combined[i] = selected[i] + c.processing + c.ready;
            }
            (value,) = Opening.evaluate(combined, combined, anchor, bridge);
        }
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
        (,,,, bool active,,,,,,,,,,) = manager.protocolConfig();
        if (!active) return (0, false, 9);
        uint256 m = type(uint256).max;
        (eligibleBase,) = eligibility([m, m, m]);
        address[4] memory a = legs();
        (uint256 free,,) = manager.gasAccount(address(0));
        canOpen = eligibleBase >= 2000 ether || (free < WorkCost.PURCHASE && eligibleBase != 0)
            || pairable([manager.unbatched(address(0)), manager.unbatched(a[2]), manager.unbatched(a[1])], a);
        reason = canOpen ? 0 : 8;
    }

    function processPOL() external returns (Outcome) {
        Hints memory empty;
        return request(keccak256(abi.encode(msg.sender, empty)));
    }

    function processPOLWithHints(Hints calldata hints) external returns (Outcome) {
        validate(hints);
        return request(keccak256(abi.encode(msg.sender, hints)));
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
        rotation = (turn + 1) % 6;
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
        (uint256 free,,) = manager.gasAccount(address(0));
        if (free <= WorkCost.DIRECT) {
            Cell storage native = cells[address(0)];
            uint256 available = w.opening[0] >= PoolMath.D ? 0 : native.processing + native.ready;
            if (w.opening[0] >= PoolMath.D || available >= PoolMath.D) {
                bytes32 op = begin(w, kind + 3);
                uint256 paid = manager.refill(ticket, available);
                if (available != 0) {
                    uint256 ticks = paid * PoolMath.D;
                    uint256 first = ticks < native.processing ? ticks : native.processing;
                    native.processing -= first;
                    if (ticks > first) native.ready -= ticks - first;
                    report(op, address(0));
                }
                emit JobResult(op, w.actor, kind + 3, Outcome.Complete);
                return Outcome.Complete;
            }
        }
        // The sender-paid profile excludes delegated and nested senders.
        bool deferValuation;
        if (turn >= 3) {
            uint8 action = turn - 3;
            (, address feed, address igra, address zeal,,,,,,,,,,, uint64 last) = manager.protocolConfig();
            bool ready = action < 2
                ? locked[action * 2] != 0 && locked[action * 2 + 1] != 0
                    && block.timestamp >= (action == 0 ? maturityA : maturityB)
                : (last == 0 || block.timestamp >= uint256(last) + 3600)
                    && (cells[address(0)].processing | cells[igra].processing | cells[zeal].processing
                                | cells[address(0)].ready | cells[igra].ready | cells[zeal].ready) != 0;
            if (ready) {
                // A funded job owns its turn. Do not retry a valuation on the same
                // automatic conversion slot if the job cannot be paid. The first
                // three turns still service admission and direct pairing.
                bool funded = WorkCost.direct(w.actor) && free >= WorkCost.forecast();
                deferValuation = !funded && kind == 30 && action == 2;
                if (funded) {
                    if (action == 2 && free < WorkCost.PURCHASE && (WorkCost.TARGET - free) / 100 < WorkCost.forecast())
                    {
                        return Outcome.Deferred;
                    }
                    Work.Market memory m;
                    m.asset = [address(0), igra, zeal];
                    bytes32 workId = begin(w, kind + 4 + action);
                    WorkData.Receipt memory receipt =
                        perform(ticket, workId, manager, m, IPriceOracle(feed), action, free, last);
                    uint256 spent = entry - gasleft();
                    WorkCost.check(spent, receipt.units);
                    emit Metered(workId, spent, receipt.units);
                    emit JobResult(workId, w.actor, kind + 4 + action, Outcome.Complete);
                    return Outcome.Complete;
                }
            }
        }
        turn %= 3;
        // Each class has a dedicated first turn. Never advance twice on one ticket.
        address[4] memory assets = [address(0), w.candidates[2], w.candidates[1], w.candidates[2]];
        bytes32 job = operation(w, kind + 1);
        for (uint256 i; i < 3; ++i) {
            if (turn == 0) {
                uint256[3] memory amounts = [w.opening[0], w.opening[1], w.opening[2]];
                bool direct = pairable(amounts, assets);
                uint256 eligible;
                if (!direct && !deferValuation && (amounts[0] != 0 || amounts[1] != 0 || amounts[2] != 0)) {
                    (eligible, amounts) = eligibility(amounts);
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
            } else if (turn == 1 ? prepare(job, assets, kind + 1) : allocate(job, assets, kind + 1)) {
                emit JobResult(job, w.actor, kind + 1, Outcome.Complete);
                return Outcome.Complete;
            }
            turn = (turn + 1) % 3;
        }
        return Outcome.Deferred;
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
        (, address feed,,,,,,,,,,,,,) = manager.protocolConfig();
        (uint256 anchor, uint256 bridge, uint128[6] memory p) = IPriceOracle(feed).allocation();
        if (anchor == 0 || bridge == 0) return false;
        Admission.Pair[2] memory cores;
        for (uint256 i; i < 2; ++i) {
            cores[i] = Admission.Pair(p[3 * i], p[3 * i + 1], p[3 * i + 2], WorkCost.forecast());
        }
        return reserve(op, assets, kind, cores, anchor, bridge);
    }
}
