// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PriceOracle} from "../src/core/PriceOracle.sol";

import {ManagerSetup} from "./Manager.t.sol";
import {DonationToken} from "./Activation.t.sol";
import {POLManager} from "../src/core/POLManager.sol";
import {Opening} from "../src/libraries/Opening.sol";
import {
    IPoolManager,
    IIndependentPool,
    ILog,
    Hints,
    Trade,
    Seed,
    Add,
    Exit
} from "../src/interfaces/ZEAL2Interfaces.sol";

contract OpeningTest is ManagerSetup {
    POLManager pol;
    uint256 constant D = 250000;
    uint256 constant Q = 1 << 128;

    function setUp() public override {
        super.setUp();
        pol = new POLManager(IPoolManager(address(m)));
        launch();
        vm.etch(bindings.oracle,address(new PriceOracle(IPoolManager(address(m)))).code);
    }

    function testMixedAssetsRemainIndependent() external {
        vm.deal(address(this), 5000000 ether);
        DonationToken unpriced = new DonationToken();
        unpriced.mint(address(this), 5000000 ether);
        unpriced.approve(address(m), 5000000 ether);
        Seed memory s = seed(100);
        s.key.asset1 = address(unpriced);
        s.amounts = [uint256(1000000 ether), 1000000 ether];
        (bytes32 id,, uint128 minted) = m.seedPool{value: 100 ether + (1000000 ether)}(s, false);
        Add memory add = Add(id, 1, [uint256(1 ether), 1 ether], 1, [uint32(0), 0], address(this), END);
        (uint128 more,) = m.addLiquidity{value: 1 ether}(add);
        // Smallest input earning at least 2,000 base-asset units of POL at 100 bps.
        uint256 input = (2000 ether * D + 149) / 150;
        uint256 earned = input * 150;
        require(earned >= 2000 ether * D && earned - 150 < 2000 ether * D);
        Trade memory t = trade(100, true, input, 1);
        t.hop.assetIn = address(unpriced);
        t.ui = address(0);
        m.swapExactIn(t);
        Hints memory hints;
        hints.assets = new address[](1);
        hints.assets[0] = address(unpriced);
        (uint256 value, bool canOpen, uint8 reason) = pol.preview(hints);
        require(value == 100 ether && !canOpen && reason == 8);
        require(m.unbatched(address(unpriced)) == earned);
        t.hop.assetIn = address(0);
        t.hop.assetOut = address(unpriced);
        m.swapExactIn{value: t.specified}(t);
        (value, canOpen, reason) = pol.preview(hints);
        require(value == 2100 ether && canOpen && reason == 0);
        IIndependentPool pool = IIndependentPool(m.poolAddress(id));
        uint256[2] memory out = pool.exitSelf(Exit(id, 1, minted + more, [uint256(1), 1], false, address(this), END));
        require(out[0] > 0 && out[1] > 0 && pool.account(address(this)).ordinary == 0);
        require(m.unbatched(address(unpriced)) == earned && m.unbatched(address(0)) == earned + 100 ether * D);
        (uint256 base, uint256 ticks, uint256 surplus, bool covered) = m.custody(address(unpriced));
        require(covered && ticks == ((earned + D - 1) / D) * D && base == (earned + D - 1) / D && surplus == 0);
    }

    function testPreviewCandidateBounds() external {
        Hints memory h;
        h.assets = new address[](10);
        for (uint160 i; i < 10; ++i) {
            h.assets[i] = address(i + 1);
        }
        (uint256 v, bool open, uint8 reason) = pol.preview(h);
        require(v == 0 && !open && reason == 8);
        h.assets[9] = h.assets[8];
        expect(ILog.InvalidWitness.selector);
        pol.preview(h);
        h.assets = new address[](11);
        expect(ILog.InvalidWitness.selector);
        pol.preview(h);
    }

    function testOpeningCapAndSingleFloor() external pure {
        uint256[3] memory beforeStock = [994 ether * D, uint256(1), 1];
        uint256[3] memory current = [1000 ether * D, uint256(1), 1];
        (uint256 value, uint256[3] memory debit) = Opening.evaluate(beforeStock, current, 0, 0);
        require(value == 994 ether && debit[0] == 994 ether * D && debit[1] == 0 && debit[2] == 0);
        current[0] = 1000 ether * D - 1;
        beforeStock[0] = 1000 ether * D;
        (value, debit) = Opening.evaluate(beforeStock, current, Q / 2, Q);
        require(value == 1000 ether && debit[0] == current[0] && debit[1] == 1 && debit[2] == 1);
        (value, debit) = Opening.evaluate(beforeStock, current, Q / 2, 0);
        require(value == 1000 ether - 1 && debit[1] == 0 && debit[2] == 1);
    }
}
