// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {ManagerSetup} from "./Manager.t.sol";
import {PoolManager} from "../src/core/PoolManager.sol";
import {
    IIndependentPool,
    ILog,
    IUser,
    Key,
    Trade,
    Hop,
    Fill,
    LocalAccount,
    Seed,
    Add,
    Exit
} from "../src/interfaces/ZEAL2Interfaces.sol";
import {DonationToken} from "./Activation.t.sol";

// This unprivileged external user owns its intermediate assets and aggregate limit.
contract ExternalCaller {
    error AggregateLimit();
    receive() external payable {}

    function compose(PoolManager manager, DonationToken asset, uint256 minimum) external payable {
        Trade memory first =
            Trade(Hop(address(0), address(asset), 20, 1), msg.value, 1, address(this), address(0), type(uint64).max);
        Fill memory f = manager.swapExactIn{value: msg.value}(first);
        asset.approve(address(manager), f.output);
        Trade memory second =
            Trade(Hop(address(asset), address(0), 100, 1), f.output, 1, address(this), address(0), type(uint64).max);
        Fill memory g = manager.swapExactIn(second);
        if (g.output < minimum) revert AggregateLimit();
        (bool ok,) = msg.sender.call{value: g.output}("");
        require(ok);
    }
}

contract CompositionTest is ManagerSetup {
    ExternalCaller caller;
    IIndependentPool p;
    IIndependentPool q;

    function setUp() public override {
        super.setUp();
        launch();
        z.mint(address(this), 2000);
        z.approve(address(m), 2000);
        (bytes32 id,,) = m.seedPool{value: 100 ether + (1000)}(seed(20), false);
        p = IIndependentPool(m.poolAddress(id));
        (id,,) = m.seedPool{value: 100 ether + (1000)}(seed(100), false);
        q = IIndependentPool(m.poolAddress(id));
        caller = new ExternalCaller();
    }

    function testIndependentContractComposition() external {
        uint256 before = address(this).balance;
        caller.compose{value: 100}(m, z, 81);
        require(
            address(this).balance == before - 19 && address(caller).balance == 0 && z.balanceOf(address(caller)) == 0
        );
        require(m.unbatched(address(0)) == 200 ether * 250000 + 3000 && m.unbatched(address(z)) == 13500);
        require(address(p).balance == 1099 && address(q).balance == 919);
        require(z.balanceOf(address(p)) == 910 && z.balanceOf(address(q)) == 1089);
        (uint256 free,) = m.gasReserve();
        require(free == 300 ether);
    }

    function testOuterMinimumRollsBackBothSwaps() external {
        bytes32 pre = keccak256(abi.encode(p.account(address(this)), q.account(address(this))));
        uint256 before = address(this).balance;
        expect(ExternalCaller.AggregateLimit.selector);
        caller.compose{value: 100}(m, z, 82);
        require(pre == keccak256(abi.encode(p.account(address(this)), q.account(address(this)))));
        require(m.unbatched(address(0)) == 200 ether * 250000 + 0 && m.unbatched(address(z)) == 0);
        require(address(m).balance == 500 ether && z.balanceOf(address(m)) == 0 && address(this).balance == before);
        require(
            address(p).balance == 1000 && address(q).balance == 1000 && z.balanceOf(address(p)) == 1000
                && z.balanceOf(address(q)) == 1000
        );
        require(z.allowance(address(caller), address(m)) == 0 && z.balanceOf(address(caller)) == 0);
        caller.compose{value: 100}(m, z, 81);
    }

    function testLegacySelectorsAndInvalidSingleHop() external {
        bytes4[5] memory retired = [bytes4(0x82efc131), 0xa87fcf63, 0xb5cf8a1a, 0xfa5a7c21, 0x39a05377];
        for (uint256 i; i < retired.length; i++) {
            (bool ok,) = address(m).call(abi.encodePacked(retired[i]));
            require(!ok);
        }
        Trade memory t = trade(20, false, 100, 90);
        t.hop.epoch = 2;
        vm.expectRevert(abi.encodeWithSelector(ILog.StaleEpoch.selector, keccak256(abi.encode(seed(20).key))));
        m.swapExactIn{value: 100}(t);
        t.hop.assetOut = address(0);
        expect(ILog.InvalidKey.selector);
        m.swapExactIn{value: 100}(t);
    }

    function testSinglePoolRoundingAndExitQuote() external {
        m.swapExactIn{value: 100}(trade(20, false, 100, 90));
        bytes32 id = keccak256(abi.encode(seed(20).key));
        Add memory order = Add(id, 1, [uint256(100), 100], 90, [uint32(1000000), 1000000], address(this), END);
        z.mint(address(this), 100);
        z.approve(address(m), 100);
        (uint128 minted, uint256[2] memory cost) = m.addLiquidity{value: 100}(order);
        require(minted == 90 && cost[0] == 99 && cost[1] == 82);
        (uint256[2] memory out, uint256[2] memory tails, bool closes) = p.quoteExit(address(this), 1, 1090);
        require(closes && tails[0] == 245000 && tails[1] == 0);
        uint256[2] memory paid = m.removeLiquidity(Exit(id, 1, 1090, out, false, address(this), END));
        require(paid[0] == 1198 && paid[1] == 992);
    }
}

interface SnapshotVm {
    function snapshotState() external returns (uint256);
    function revertToStateAndDelete(uint256) external returns (bool);
}

contract MatrixTest is ManagerSetup {
    function testTwentyFourIndependentManagerFills() external {
        launch();
        z.mint(address(this), 1000000);
        z.approve(address(m), 1000000);
        uint16[3] memory tiers = [uint16(20), 50, 100];
        SnapshotVm snapshots = SnapshotVm(address(vm));
        for (uint256 k; k < 3; k++) {
            uint16 f = tiers[k];
            if (f != 50) m.seedPool{value: 100 ether + (1000)}(seed(f), false);
            IIndependentPool p = IIndependentPool(m.poolAddress(m.poolId(address(0), address(z), f)));
            for (uint256 j; j < 8; j++) {
                uint256 save = snapshots.snapshotState();
                check(p, f, j & 1 != 0, j & 2 != 0, j & 4 != 0);
                require(snapshots.revertToStateAndDelete(save));
            }
        }
    }

    function check(IIndependentPool p, uint16 fee, bool reverse, bool exactOut, bool ui) private {
        uint256 i = reverse ? 1 : 0;
        LocalAccount memory l = p.account(address(this));
        uint256 x0 = l.state.reserves[i];
        uint256 y0 = l.state.reserves[1 - i];
        uint256 amount = 40;
        uint256 out = 7;
        uint256 h = 10000 - uint256(fee);
        if (exactOut) {
            uint256 den = (y0 - 250000 * out) * h;
            amount = (10000 * x0 * out + den - 1) / den;
        } else {
            out = y0 * amount * h / (10000 * x0 + 250000 * amount * h);
        }
        Trade memory t = trade(fee, reverse, exactOut ? out : amount, exactOut ? amount + 3 : out);
        if (!ui) t.ui = address(0);
        uint256 before = address(this).balance;
        uint256 tokens = z.balanceOf(address(this));
        uint256 value = reverse ? 0 : (exactOut ? t.limit : amount);
        Fill memory result = exactOut ? m.swapExactOut{value: value}(t) : m.swapExactIn{value: value}(t);
        require(result.input == amount && result.output == out && result.refund == (exactOut && !reverse ? 3 : 0));
        require(address(this).balance == (reverse ? before + out : before - amount));
        require(z.balanceOf(address(this)) == (reverse ? tokens - amount : tokens + out));
        uint256 units = amount * fee / 2;
        LocalAccount memory end = p.account(address(this));
        require(
            end.state.reserves[i] == x0 + 250000 * amount - 5 * units && end.state.reserves[1 - i] == y0 - 250000 * out
        );
        require(end.current[i] == (ui ? units : 2 * units) && end.tags[i] == (250000 - (ui ? 4 : 3) * units % 250000) % 250000);
        require(m.uiCredit(address(this), t.hop.assetIn) == (ui ? units : 0));
        require(m.unbatched(t.hop.assetIn) == units * 3 + (reverse ? 0 : uint256(fee == 100 ? 200 ether : 100 ether) * 250000));
        (uint256 actual, uint256 ticks, uint256 surplus, bool covered) = m.custody(t.hop.assetIn);
        require(covered && ticks == actual * 250000 && surplus == 0);
    }
}
