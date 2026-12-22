// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {Token, Driver, LocalVm} from "./Pool.t.sol";
import {IndependentPool} from "../src/core/IndependentPool.sol";
import {Key} from "../src/interfaces/ZEAL2Interfaces.sol";
import {Inventory} from "../src/core/Inventory.sol";
import {PoolMath as P} from "../src/libraries/PoolMath.sol";
import {Admission} from "../src/libraries/Admission.sol";

interface InventoryVM {
    function warp(uint256) external;
    function readFileBinary(string calldata) external view returns (bytes memory);
}

/// @dev Isolated ledger tests. The pool integration uses a test driver. No paid conversion or payable.
contract InventoryTest is Inventory {
    uint256 constant Q = 1 << 128;
    uint256 constant U = 1 ether * 250000;
    uint256 constant COST = 0.165 ether;
    InventoryVM constant vm = InventoryVM(address(uint160(uint256(keccak256("hevm cheat code")))));

    function legs() internal pure override returns (address[4] memory) {
        return [address(0), address(2), address(1), address(2)];
    }

    function pairs() private pure returns (Admission.Pair[2] memory p) {
        p[0] = Admission.Pair(uint128(20000 * U), uint128(20000 * U), 20000 ether, COST);
        p[1] = Admission.Pair(uint128(20000 * U), uint128(20000 * U), 20000 ether, COST);
    }

    function fund(uint256 n, uint256 i, uint256 z) private {
        credit(0, address(0), n);
        credit(0, address(1), i);
        credit(0, address(2), z);
        for (uint256 j; j < 3; ++j) {
            prepare(0, legs(), 1);
        }
    }

    function assign() private returns (bool) {
        return reserve(0, legs(), 1, pairs(), Q, Q);
    }

    function settle(uint8 core, uint128 shares, uint256 x, uint256 y) external {
        debit(0, core, pairs()[core], shares, [x, y]);
    }

    function reject(uint8 core, uint128 shares, uint256 x, uint256 y, bytes4 reason) private {
        try this.settle(core, shares, x, y) {
            revert();
        } catch (bytes memory data) {
            require(keccak256(data) == keccak256(abi.encodeWithSelector(reason)));
        }
    }

    function testBothCostsAndReadyRollback() external {
        uint256 half = 825 * U / 100;
        fund(half, half, 2 * half);
        for (uint256 i; i < 2; ++i) {
            Admission.Pair[2] memory p = pairs();
            p[i].liability++;
            require(!reserve(0, legs(), 1, p, Q, Q));
            require(cells[address(2)].ready == 2 * half && locked[0] == 0);
        }
        require(assign());
        require(!assign() && locked[0] == half && locked[3] == half);
    }

    function testForecastActualMintAndCombinedZeal() external {
        uint256 half = 825 * U / 100;
        fund(half, half, 2 * half - 1);
        require(!assign());
        require(cells[address(2)].ready == 2 * half - 1);
        require(!Admission.passes(pairs(), [half, half, half - 1, half + 1], Q, Q));
        fund(0, 0, 1);
        require(assign());
    }

    function testSmallIncome22500AndIndependentDestinations() external {
        for (uint256 i; i < 2; ++i) {
            fund(U / 2, U / 2, U);
            require(!assign());
        }
        fund(125 * U, 125 * U, 250 * U);
        require(assign());
        reject(0, 126 ether, 126 * U, 126 * U, NoProgress.selector);
        vm.warp(block.timestamp + 1);
        reject(0, 126 ether, 126 * U + 1, 126 * U, BadPayment.selector);
        this.settle(1, 126 ether, 126 * U, 126 * U);
        require(locked[0] == 126 * U && locked[1] == 126 * U && locked[2] == 0 && locked[3] == 0);
        reject(1, 126 ether, 126 * U, 126 * U, BadPayment.selector);
        this.settle(0, 126 ether, 126 * U, 126 * U);
        require(locked[0] + locked[1] + locked[2] + locked[3] == 0);
    }

    function testLongBlockedAAndSmallIncrements() external {
        for (uint256 i; i < 128; ++i) {
            for (uint256 j; j < 32; ++j) {
                fund(U / 2, U / 2, U);
            }
            require(assign());
            vm.warp(i + 2);
            this.settle(1, 16 ether, 16 * U, 16 * U);
            require(locked[0] == (i + 1) * 16 * U && locked[2] == 0 && locked[3] == 0);
        }
        this.settle(0, 2048 ether, 2048 * U, 2048 * U);
    }

    function testMissingLegAndNoEvidence() external {
        for (uint256 i; i < 512; ++i) {
            fund(U, 0, 2 * U);
        }
        require(!assign() && cells[address(0)].processing == 512 * U);
        fund(0, 512 * U, 0);
        require(!reserve(0, legs(), 1, pairs(), 0, Q) && !reserve(0, legs(), 1, pairs(), Q, 0));
        require(assign());
        require(locked[1] + locked[3] == 1024 * U);
    }

    function testRepeatedDifferentPricesDoNotRepriceEarmarks() external {
        fund(600 * U, 400 * U, 1000 * U);
        require(assign());
        require(locked[0] == 400 * U && locked[2] == 400 * U && cells[address(0)].ready == 200 * U);
        require(cells[address(2)].ready == 200 * U);
        fund(0, 100 * U, 100 * U);
        Admission.Pair[2] memory p = pairs();
        p[0].x *= 2;
        require(reserve(0, legs(), 1, p, 2 * Q, Q));
        require(locked[0] == 600 * U && locked[1] == 500 * U && locked[2] == 500 * U && locked[3] == 500 * U);
        require(cells[address(2)].ready == 100 * U);
    }

    function testSixAndEighteenDecimalsWithRemainders() external {
        uint256 k = 1e12;
        Admission.Pair[2] memory p = pairs();
        p[0].zeal /= uint128(k);
        p[1].zeal /= uint128(k);
        p[1].x /= uint128(k);
        fund(50 * U + 1, 50 * U / k, 100 * U / k);
        require(reserve(0, legs(), 1, p, Q * k, Q));
        require(locked[0] == 50 * U && locked[1] == 50 * U / k && locked[2] == 50 * U / k && locked[3] == 50 * U / k);
        require(cells[address(0)].ready == 1);
    }

    function testTenThousandCreditsWithBlockedCore() external {
        for (uint256 j = 1; j <= 10000; ++j) {
            uint256 amount = U / 10;
            credit(bytes32(j), address(0), amount);
            credit(bytes32(j), address(1), amount);
            credit(bytes32(j), address(2), 2 * amount);
            prepare(bytes32(j), legs(), 1);
            if (j % 100 == 0) require(assign());
            require(cells[address(0)].ready + locked[0] == j * amount);
            require(cells[address(1)].ready + locked[2] == j * amount);
            require(cells[address(2)].ready + locked[1] + locked[3] == 2 * j * amount);
            require(locked[0] == locked[2] && locked[1] == locked[3]);
        }
    }

    function testFuzzJointConservation(uint88 x, uint88 y, uint88 z) external {
        fund(x, y, z);
        assign();
        for (uint256 i; i < 2; ++i) {
            require(locked[2 * i] == locked[2 * i + 1] && locked[2 * i] == locked[0]);
        }
        require(cells[address(0)].processing + cells[address(0)].ready + locked[0] == x);
        require(cells[address(1)].processing + cells[address(1)].ready + locked[2] == y);
        require(cells[address(2)].processing + cells[address(2)].ready + locked[1] + locked[3] == z);
    }

    function testArchivedObservedInputsAndRepricedVectors() external {
        bytes memory data = vm.readFileBinary("test/fixtures/postings-a.bin");
        require(data.length == 2193 * 192);
        for (uint256 i; i < 2193; ++i) {
            uint256[6] memory r;
            assembly ("memory-safe") { mcopy(r, add(add(data, 32), mul(i, 192)), 192) }
            address asset = address(uint160(r[0]));
            uint256 unit = r[1] * r[2];
            // Retired market tiers are historical arithmetic fixtures only.
            P.Fees memory f = r[2] < 20
                ? P.Fees(20 * unit, (4 - r[3]) * unit, unit, r[3] * unit)
                : P.fees(r[1], r[2], r[3] != 0);
            if (r[2] >= 20) {
                require(f.lp == 45 * unit / 2 && f.pll == (2 - r[3]) * unit / 2 && f.ui == r[3] * unit / 2);
            } else {
                require(f.lp == 20 * unit && f.pll == unit && f.ui == r[3] * unit);
            }
            require(f.pol == r[4]);
            require(f.lp + f.pll + f.ui + f.pol == 25 * unit);
            // Separate replay namespaces for observed and recomputed input scenarios.
            if (i >= 1020) asset = address(uint160(asset) ^ 1);
            credit(bytes32(i), asset, f.pol);
            require(cells[asset].processing == r[5] && cells[asset].ready == 0);
        }
    }

    function pairedMint(Driver driver, IndependentPool pool, Key memory key, uint8 core, bool failAfter) external {
        uint256 slot = 2 * core;
        uint256[2] memory budget = [locked[slot], locked[slot + 1]];
        driver.arm(pool, key, budget[0] / P.D, budget[1] / P.D);
        LocalVm(address(vm)).prank(address(driver));
        (uint128 minted, uint256[2] memory costs,) =
            pool.depositLocal{value: core == 0 ? budget[0] / P.D : 0}(0, 1, budget, [uint32(0), 0]);
        debit(0, core, pairs()[core], minted, costs);
        if (failAfter) revert("atomic");
    }

    function testIndependentPermanentMintsAndLateRollback() external {
        Driver driver = new Driver();
        Token x = new Token();
        Token z = new Token();
        LocalVm(address(vm)).deal(address(driver), 30000 ether);
        x.mint(address(driver), 30000 ether);
        z.mint(address(driver), 50000 ether);
        Key memory a = Key(address(0), address(z), 50);
        Key memory b = address(x) < address(z) ? Key(address(x), address(z), 50) : Key(address(z), address(x), 50);
        IndependentPool left = driver.create(a, true);
        IndependentPool right = driver.create(b, true);
        driver.seed(left, a, 0, 20000 ether, true);
        driver.seed(right, b, 0, 20000 ether, true);
        fund(100 * U, 100 * U, 200 * U);
        require(assign());
        vm.warp(block.timestamp + 1);
        try this.pairedMint(driver, left, a, 0, true) {
            revert();
        } catch Error(string memory why) {
            require(keccak256(bytes(why)) == keccak256("atomic"));
        }
        require(left.account(address(this)).state.pol == 20000 ether && address(left).balance == 20000 ether);
        require(z.balanceOf(address(left)) == 20000 ether && locked[0] == 100 * U && locked[1] == 100 * U);
        this.pairedMint(driver, right, b, 1, false);
        require(locked[2] + locked[3] == 0 && locked[0] == 100 * U && locked[1] == 100 * U);
        require(right.account(address(this)).state.pol == 20100 ether && right.account(address(this)).ordinary == 0);
        this.pairedMint(driver, left, a, 0, false);
        require(left.account(address(this)).state.pol == 20100 ether && left.account(address(this)).ordinary == 0);
        require(locked[0] + locked[1] == 0);
    }
}
