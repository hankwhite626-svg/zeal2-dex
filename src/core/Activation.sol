// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {WorkCost} from "../libraries/WorkCost.sol";

import {Settlement} from "./Settlement.sol";
import {PoolCreation} from "./PoolCreation.sol";
import {IIndependentPool, Key, Seed, LocalAccount} from "../interfaces/ZEAL2Interfaces.sol";
import {PoolId} from "../libraries/PoolId.sol";
import {PoolMath as P} from "../libraries/PoolMath.sol";
import {Delivery} from "../libraries/Delivery.sol";

abstract contract Activation is Settlement, PoolCreation {
    struct Plan {
        address igra;
        address zeal;
        address nativeDonor;
        address igraDonor;
        address zealDonor;
        uint256[4] amounts;
    }
    // Constructor-only token bindings, like the donor addresses below.
    // Read the same slots across calls instead of embedding repeated address literals.
    address internal igraToken;
    address internal zealToken;
    // Constructor-only storage. No runtime write paths or setters.
    address private nativeDonor;
    address private igraDonor;
    address private zealDonor;
    uint256 internal a0;
    uint256 internal a1;
    uint256 internal b0;
    uint256 internal b1;
    bool internal activated;

    constructor(Plan memory p) {
        if (p.igra == address(0) || p.zeal == address(0) || p.igra == p.zeal) revert InvalidKey();
        if (p.nativeDonor == address(0) || p.igraDonor == address(0) || p.zealDonor == address(0)) revert Denied();
        igraToken = p.igra;
        zealToken = p.zeal;
        nativeDonor = p.nativeDonor;
        igraDonor = p.igraDonor;
        zealDonor = p.zealDonor;
        a0 = p.amounts[0];
        a1 = p.amounts[1];
        b0 = p.amounts[2];
        b1 = p.amounts[3];
        P.seed(a0, a1);
        P.seed(b0, b1);
    }

    function registerPool(Key memory key, bool core) internal returns (IIndependentPool pool) {
        bytes32 id = PoolId.id(key);
        if (registry[id] != address(0)) revert InvalidKey();
        pool = createPool(key, core);
        LocalAccount memory empty = pool.account(address(0));
        if (PoolId.id(empty.state.key) != id || empty.state.epoch != 0 || empty.state.status != 0) revert InvalidKey();
        registry[id] = address(pool);
        if (key.asset0 == address(this) || key.asset1 == address(this)) revert InvalidKey();
        adjacency[key.asset0].push(id);
        adjacency[key.asset1].push(id);
        if (core) {
            indexedAsset[key.asset0] = true;
            indexedAsset[key.asset1] = true;
        }
        emit Registered(id, address(pool));
    }

    function activate() public payable virtual {
        if (activated || msg.sender != nativeDonor) revert Denied();
        if (msg.value != a0 + WorkCost.TARGET) revert BadPayment();
        bytes32 op = enter(9, 20);
        receivedNative(op);
        uint256 nativeExtra = surplus(address(0)) - msg.value;
        uint256 igraExtra = surplus(igraToken);
        uint256 zealExtra = surplus(zealToken);
        Key memory a = Key(address(0), zealToken, 50);
        Key memory b = PoolId.canonical(igraToken, zealToken, 50);
        IIndependentPool poolA = registerPool(a, true);
        IIndependentPool poolB = registerPool(b, true);
        collect(op, zealToken, zealDonor, a1 + b1);
        collect(op, igraToken, igraDonor, b0);
        seedCore(op, poolA, a, [a0, a1]);
        seedCore(op, poolB, b, b.asset0 == igraToken ? [b0, b1] : [b1, b0]);
        free = WorkCost.TARGET;
        reconcile(address(0), nativeExtra);
        reconcile(igraToken, igraExtra);
        reconcile(zealToken, zealExtra);
        activated = true;
        emit Activated(PoolId.id(a), PoolId.id(b), free);
        completed(op, 20);
        phase = 0;
    }

    function collect(bytes32 op, address asset, address from, uint256 n) internal {
        if (asset == address(0) || from == address(this) || from == address(0) || n == 0) revert BadPayment();
        uint256 opening = Delivery.funds(asset, address(this));
        uint256 available = Delivery.funds(asset, from);
        if (available < n || opening > type(uint256).max - n) revert BadPayment();
        bytes memory data = abi.encodeWithSignature("transferFrom(address,address,uint256)", from, address(this), n);
        bool ok = Delivery.transferToken(asset, data);
        if (!ok || Delivery.funds(asset, address(this)) != opening + n || Delivery.funds(asset, from) != available - n)
        {
            revert TransferMismatch(asset);
        }
        received(op, from, asset, n);
    }

    function seedCore(bytes32 op, IIndependentPool pool, Key memory key, uint256[2] memory amounts) private {
        uint256 native = key.asset0 == address(0) ? amounts[0] : 0;
        uint128 expected = uint128(P.seed(amounts[0], amounts[1]));
        arm(op, key, amounts, 0);
        uint128 minted =
            pool.seedLocal{value: native}(op, Seed(key, 0, amounts, expected, address(this), type(uint64).max), true);
        disarm();
        nativeToPool(op, address(pool), native);
        LocalAccount memory l = pool.account(address(this));
        if (
            minted != expected || l.state.pol != expected || l.state.supply != expected || l.state.epoch != 1
                || l.state.status != 1 || l.state.reserves[0] != amounts[0] * D || l.state.reserves[1] != amounts[1] * D
        ) revert BadPayment();
    }
}
