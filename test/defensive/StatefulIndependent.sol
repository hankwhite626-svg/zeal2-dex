// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PoolManager} from "../../src/core/PoolManager.sol";
import {POLManager} from "../../src/core/POLManager.sol";
import {PriceOracle} from "../../src/core/PriceOracle.sol";
import {Activation} from "../../src/core/Activation.sol";
import {DonationToken} from "../../test/Activation.t.sol";
import {
    IPoolManager,
    IIndependentPool,
    Key,
    Seed,
    Add,
    Exit,
    Trade,
    Hop,
    LocalAccount,
    Fill,
    Outcome
} from "../../src/interfaces/ZEAL2Interfaces.sol";

// Only ordinary, valid user operations with synthetic test assets.
contract NormalUser {
    PoolManager immutable manager;
    DonationToken immutable token;

    constructor(PoolManager m, DonationToken t) payable {
        manager = m;
        token = t;
        t.approve(address(m), type(uint256).max);
    }
    receive() external payable {}

    function swap(uint16 fee, uint256 n, bool reverse) external returns (Fill memory) {
        Trade memory t = Trade(
            Hop(reverse ? address(token) : address(0), reverse ? address(0) : address(token), fee, 1),
            n,
            1,
            address(this),
            address(this),
            type(uint64).max
        );
        return manager.swapExactIn{value: reverse ? 0 : n}(t);
    }

    function add(bytes32 id, uint256 n) external returns (uint128, uint256[2] memory) {
        return manager.addLiquidity{value: n}(
            Add(id, 1, [n, n], 1, [uint32(1000000), uint32(1000000)], address(this), type(uint64).max)
        );
    }

    function remove(bytes32 id, uint128 n) external returns (uint256[2] memory) {
        return manager.removeLiquidity(Exit(id, 1, n, [uint256(0), 0], false, address(this), type(uint64).max));
    }

    function claim(bool reverse) external returns (uint256) {
        return manager.claimUI(reverse ? address(token) : address(0));
    }
}

interface FixtureVM {
    function getCode(string calldata name) external returns (bytes memory);
}

contract StatefulIndependent {
    // Load the exact release artifacts so this test constructor does not embed every peer.
    function construct(string memory name, bytes memory args) private returns (address result) {
        FixtureVM vm = FixtureVM(address(uint160(uint256(keccak256("hevm cheat code")))));
        bytes memory init = bytes.concat(vm.getCode(name), args);
        require(init.length <= 49152);
        assembly ("memory-safe") { result := create(0, add(init, 32), mload(init)) }
        require(result.code.length > 0 && result.code.length <= 24576);
    }

    uint256 constant D = 250000;
    PoolManager m;
    POLManager pol;
    PriceOracle oracle;
    DonationToken x;
    DonationToken z;
    NormalUser[3] users;
    bytes32[5] pools;
    uint16[3] rates = [uint16(20), 50, 100];
    uint256[5] public successful;
    uint256[5] public attempted;
    uint256[5] public reverted;
    uint256[5] public skipped;
    uint256[5] public deferred;
    uint256[2][3] expectedWallet;
    uint256[2][3] expectedCredit;
    uint256[3][3] expectedShares;
    bool ledgerHealthy = true;

    function check(bool ok) private {
        if (!ok) ledgerHealthy = false;
    }

    function ceil(uint256 numerator, uint256 y) private pure returns (uint256) {
        return (numerator + y - 1) / y;
    }

    constructor() payable {
        // Creation order: two test-token contracts, POL, oracle, manager.
        x = new DonationToken();
        z = new DonationToken();
        address planned = address(uint160(uint256(keccak256(abi.encodePacked(hex"d694", address(this), uint8(5))))));
        pol = POLManager(construct("POLManager.sol:POLManager", abi.encode(planned)));
        oracle = PriceOracle(construct("PriceOracle.sol:PriceOracle", abi.encode(planned)));
        Activation.Plan memory p = Activation.Plan(
            address(x),
            address(z),
            address(this),
            address(this),
            address(this),
            [uint256(1000 ether), 1000 ether, 1000 ether, 1000 ether]
        );
        PoolManager.Bindings memory b = PoolManager.Bindings(
            block.chainid,
            planned,
            address(pol),
            address(oracle),
            [address(pol).codehash, address(oracle).codehash, address(x).codehash, address(z).codehash]
        );
        m = PoolManager(payable(construct("PoolManager.sol:PoolManager", abi.encode(p, b))));
        require(address(m) == planned);
        x.mint(address(this), 100000 ether);
        z.mint(address(this), 100000 ether);
        x.approve(address(m), type(uint256).max);
        z.approve(address(m), type(uint256).max);
        m.activate{value: 1300 ether}();
        pools[0] = m.poolId(address(0), address(z), 50);
        pools[1] = m.poolId(address(x), address(z), 50);
        for (uint256 i; i < 3; i++) {
            users[i] = new NormalUser{value: 10000 ether}(m, x);
            x.mint(address(users[i]), 10000 ether);
            expectedWallet[i] = [uint256(10000 ether), 10000 ether];
            expectedShares[i][i] = 1000 ether;
            (pools[2 + i],,) = m.seedPool{value: 100 ether + (1000 ether)}(
                Seed(
                    Key(address(0), address(x), rates[i]),
                    0,
                    [uint256(1000 ether), 1000 ether],
                    1,
                    address(users[i]),
                    type(uint64).max
                )
            , false);
        }
    }
    receive() external payable {}

    function trade(uint8 actor, uint8 pool, uint64 amount, bool reverse) external {
        ++attempted[0];
        uint256 a = actor % 3;
        uint256 k = pool % 3;
        uint256 n = uint256(amount) % 0.1 ether + 0.001 ether;
        uint256 i = reverse ? 1 : 0;
        uint256 j = 1 - i;
        LocalAccount memory l = IIndependentPool(m.poolAddress(pools[2 + k])).account(address(users[a]));
        uint256 net = n * (10000 - rates[k]);
        uint256 predicted = uint256(l.state.reserves[j]) * net * 25 / (uint256(l.state.reserves[i]) + net * 25) / D;
        try users[a].swap(rates[k], n, reverse) returns (Fill memory f) {
            ++successful[0];
            check(f.input == n && f.output == predicted && f.refund == 0);
            expectedWallet[a][i] -= n;
            expectedWallet[a][j] += predicted;
            expectedCredit[a][i] += n * uint256(rates[k]) / 2;
        } catch {
            ++reverted[0];
        }
    }

    function add(uint8 actor, uint8 pool, uint64 amount) external {
        ++attempted[1];
        uint256 a = actor % 3;
        uint256 k = pool % 3;
        uint256 n = uint256(amount) % 0.1 ether + 0.001 ether;
        LocalAccount memory l = IIndependentPool(m.poolAddress(pools[2 + k])).account(address(users[a]));
        uint256 s = l.state.supply;
        uint256 left = n * D * s / l.state.reserves[0];
        uint256 right = n * D * s / l.state.reserves[1];
        uint256 mint = left < right ? left : right;
        uint256 p0 = ceil(mint * l.state.reserves[0], s * D);
        uint256 p1 = ceil(mint * l.state.reserves[1], s * D);
        try users[a].add(pools[2 + k], n) returns (uint128 minted, uint256[2] memory paid) {
            ++successful[1];
            check(minted == mint && paid[0] == p0 && paid[1] == p1);
            expectedShares[a][k] += mint;
            expectedWallet[a][0] -= p0;
            expectedWallet[a][1] -= p1;
        } catch {
            ++reverted[1];
        }
    }

    function remove(uint8 actor, uint8 pool, uint16 fraction) external {
        ++attempted[2];
        uint256 a = actor % 3;
        uint256 k = pool % 3;
        bytes32 id = pools[2 + k];
        LocalAccount memory l = IIndependentPool(m.poolAddress(id)).account(address(users[a]));
        uint128 n = uint128(expectedShares[a][k] * (uint256(fraction) % 10 + 1) / 100);
        if (n == 0) {
            ++skipped[2];
            return;
        }
        uint256 p0 = uint256(l.state.reserves[0]) * n / (uint256(l.state.supply) * D);
        uint256 p1 = uint256(l.state.reserves[1]) * n / (uint256(l.state.supply) * D);
        try users[a].remove(id, n) returns (uint256[2] memory paid) {
            ++successful[2];
            check(paid[0] == p0 && paid[1] == p1);
            expectedShares[a][k] -= n;
            expectedWallet[a][0] += p0;
            expectedWallet[a][1] += p1;
        } catch {
            ++reverted[2];
        }
    }

    function claim(uint8 actor, bool reverse) external {
        ++attempted[3];
        uint256 a = actor % 3;
        uint256 i = reverse ? 1 : 0;
        uint256 n = expectedCredit[a][i] / D;
        if (n == 0) {
            ++skipped[3];
            return;
        }
        try users[a].claim(reverse) returns (uint256 actual) {
            ++successful[3];
            check(actual == n);
            expectedCredit[a][i] -= n * D;
            expectedWallet[a][i] += n;
        } catch {
            ++reverted[3];
        }
    }

    function process() external {
        ++attempted[4];
        try pol.processPOL() returns (Outcome outcome) {
            if (outcome == Outcome.Complete) ++successful[4];
            else ++deferred[4];
        } catch {
            ++reverted[4];
        }
    }

    function echidna_independent_user_ledger() external view returns (bool) {
        if (!ledgerHealthy) return false;
        for (uint256 a; a < 3; a++) {
            address u = address(users[a]);
            if (u.balance != expectedWallet[a][0] || x.balanceOf(u) != expectedWallet[a][1]) return false;
            if (m.uiCredit(u, address(0)) != expectedCredit[a][0] || m.uiCredit(u, address(x)) != expectedCredit[a][1])
            {
                return false;
            }
            for (uint256 k; k < 3; k++) {
                if (IIndependentPool(m.poolAddress(pools[k + 2])).account(u).ordinary != expectedShares[a][k]) {
                    return false;
                }
            }
        }
        for (uint256 i; i < 5; i++) {
            if (attempted[i] != successful[i] + reverted[i] + skipped[i] + deferred[i]) return false;
        }
        return true;
    }

    function echidna_manager_backing() external view returns (bool) {
        address[3] memory assets = [address(0), address(x), address(z)];
        for (uint256 i; i < 3; i++) {
            (uint256 actual, uint256 ticks, uint256 extra, bool covered) = m.custody(assets[i]);
            if (!covered || actual * D != ticks + extra * D) return false;
        }
        return true;
    }

    function echidna_pools_backing_and_supply() external view returns (bool) {
        for (uint256 i; i < 5; i++) {
            IIndependentPool p = IIndependentPool(m.poolAddress(pools[i]));
            LocalAccount memory l = p.account(address(0));
            uint256 ordinary;
            for (uint256 a; a < 3; a++) {
                ordinary += p.account(address(users[a])).ordinary;
            }
            if (ordinary + uint256(l.state.pol) + l.state.pll != l.state.supply) return false;
            for (uint256 s; s < 2; s++) {
                address token = s == 0 ? l.state.key.asset0 : l.state.key.asset1;
                uint256 actual = token == address(0) ? address(p).balance : DonationToken(token).balanceOf(address(p));
                if (actual != (uint256(l.state.reserves[s]) + l.current[s] + l.prior[s]) / D) return false;
            }
        }
        return true;
    }
}
