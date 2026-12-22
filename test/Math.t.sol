// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {PoolMath as P} from "../src/libraries/PoolMath.sol";
import {ILog} from "../src/interfaces/ZEAL2Interfaces.sol";

interface Vm {
    function readFileBinary(string calldata path) external view returns (bytes memory);
}

contract MathTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    uint256 constant D = 250000;
    uint256 constant M = type(uint128).max;

    function testMatrix() external view {
        uint256[11][40] memory rows = abi.decode(vm.readFileBinary("test/fixtures/quotes.bin"), (uint256[11][40]));
        for (uint256 i; i < 40; i++) {
            uint256[11] memory v = rows[i];
            if (v[4] < 20) {
                try this.quote(v[0], v[1], v[2], v[4]) {
                    revert();
                }
                    catch (bytes memory e) {
                    require(bytes4(e) == ILog.InvalidKey.selector);
                }
                continue;
            }
            if (v[6] == 1) require(P.exactOut(v[0], v[1], v[3], v[4]) == v[2]);
            else require(P.exactIn(v[0], v[1], v[2], v[4]) == v[3]);
            P.Fees memory k = P.fees(v[2], v[4], v[5] == 1);
            require(k.lp == v[7] && k.pol == v[8] && k.pll == v[9] && k.ui == v[10]);
        }
    }

    function testHistoricalPayouts() external view {
        uint256[4][706] memory rows = abi.decode(vm.readFileBinary("test/fixtures/exits.bin"), (uint256[4][706]));
        for (uint256 i; i < 706; i++) {
            uint256[4] memory v = rows[i];
            require(P.payout(v[0], v[1], v[2]) == v[3]);
        }
    }

    function testMintVectors() external view {
        uint256[9][256] memory rows = abi.decode(vm.readFileBinary("test/fixtures/mints.bin"), (uint256[9][256]));
        for (uint256 i; i < 256; i++) {
            uint256[9] memory v = rows[i];
            require(P.seed(v[0], v[1]) == v[2]);
            P.Mint memory m = P.mint(v[0] * D, v[1] * D, v[2], v[3], v[4], v[5] == 1);
            require(m.shares == v[6] && m.x == v[7] && m.y == v[8]);
        }
    }

    function testFuzzFeeSplit(uint96 raw, uint8 tier, bool ui) external pure {
        uint256 a = uint256(raw) + 1;
        uint256[3] memory rates = [uint256(20), 50, 100];
        uint256 f = rates[tier % 3];
        P.Fees memory k = P.fees(a, f, ui);
        uint256 total = a * f * 25;
        require(k.lp * 100 == total * 90 && k.pol * 100 == total * 6);
        require(k.pll * 100 == total * (ui ? 2 : 4) && k.ui * 100 == total * (ui ? 2 : 0));
        require(k.lp + k.pol + k.pll + k.ui == total);
        require(P.settled(D, a, f) + k.pol + k.pll + k.ui == D + a * D);
    }

    function settledForTest(uint256 x, uint256 a, uint256 f) external pure returns (uint256) {
        return P.settled(x, a, f);
    }

    function testFeeCapacityEdgeEveryTier() external view {
        uint256[3] memory rates = [uint256(20), 50, 100];
        uint256 x = M / 2;
        for (uint256 i; i < rates.length; ++i) {
            uint256 f = rates[i];
            uint256 retained = D - 5 * (f / 2);
            uint256 a = (M - x) / retained;
            require(P.settled(x, a, f) == x + a * retained);
            try this.settledForTest(x, a + 1, f) {
                revert();
            } catch (bytes memory e) {
                require(bytes4(e) == ILog.Capacity.selector);
            }
            for (uint256 j; j < 2; ++j) {
                P.Fees memory k = P.fees(M / D, f, j == 1);
                require(k.lp + k.pol + k.pll + k.ui == (M / D) * f * 25);
                require(k.lp * 100 == (M / D) * f * 25 * 90);
            }
        }
    }

    function testRoundingAndClosure() external pure {
        P.Mint memory m = P.mint(D, 10000 * D, 100, D, 100 * D, true);
        require(m.shares == 1 && m.x == D && m.y == 100 * D);
        require(P.excessPpm(m.x, D, 100, 1) == 990000);
        uint256 r = P.settled(1000 * D, 100, 50);
        require(P.payout(r, 1000, 1000) == 1099 && r % D == 237500);
        require(P.exactIn(1000000 * D, 4000000 * D, 1, 20) == 3);
        require(P.exactIn(1000 * D, 1000 * D, 1000, 100) == 497);
    }

    function quote(uint256 x, uint256 y, uint256 a, uint256 f) external pure returns (uint256) {
        return P.exactIn(x, y, a, f);
    }

    function testAllUint16Fees() external view {
        for (uint256 f; f <= type(uint16).max; ++f) {
            try this.quote(D * 1000, D * 1000, 100, f) returns (uint256 amount) {
                require((f == 20 || f == 50 || f == 100) && amount > 0);
            } catch (bytes memory e) {
                require(f != 20 && f != 50 && f != 100 && bytes4(e) == ILog.InvalidKey.selector);
            }
        }
    }

    function testRejections() external view {
        try this.quote(M, M, 1, 20) {
            revert();
        } catch (bytes memory e) {
            require(keccak256(e) == keccak256(abi.encodeWithSelector(ILog.Capacity.selector)));
        }
        try this.quote(D, D, 1, 20) {
            revert();
        } catch (bytes memory e) {
            require(keccak256(e) == keccak256(abi.encodeWithSelector(ILog.LimitViolation.selector)));
        }
        try this.quote(D, D, 1, 2) {
            revert();
        } catch (bytes memory e) {
            require(keccak256(e) == keccak256(abi.encodeWithSelector(ILog.InvalidKey.selector)));
        }
    }

    function testFuzzProduct(uint128 u, uint128 v, uint128 w, uint8 tier) external pure {
        uint256[3] memory rates = [uint256(20), 50, 100];
        uint256 f = rates[tier % 3];
        uint256 x = 1 + uint256(u) % (M / 2);
        uint256 y = M / 2 + uint256(v) % (M / 2);
        uint256 a = 2 + uint256(w) % (M / (2 * D) - 2);
        uint256 b = P.exactIn(x, y, a, f);
        uint256 full = x + a * (D - 25 * f);
        require(full * (y - D * b) >= x * y);
        require(y - D * b < D || full * (y - D * b - D) < x * y);
        require(P.settled(x, a, f) * (y - D * b) >= x * y);
        uint256 need = P.exactOut(x, y, b, f);
        require(need <= a && (x + (need - 1) * (D - 25 * f)) * (y - D * b) < x * y);
        require((x + need * (D - 25 * f)) * (y - D * b) >= x * y);
    }
}

contract TagHandler {
    uint256 public tag;
    uint256 public local;

    function accrue(uint128 raw) external {
        uint256 a = uint256(raw) % (type(uint128).max / 250000);
        uint256 shared = 4 * a * 50;
        (uint256 units, uint256 next) = P.feeTag(tag, shared);
        require(units <= a && units * 250000 + tag == shared + next);
        local += a * 250000 - shared;
        tag = next;
    }

    function deposit(uint128 debit) external {
        (uint256 units, uint256 next) = P.depositTag(tag, debit);
        require(units * 250000 + next == uint256(debit) + tag);
        local += debit;
        tag = next;
    }
}

contract TagInvariantTest {
    TagHandler private h = new TagHandler();

    function targetContracts() external view returns (address[] memory a) {
        a = new address[](1);
        a[0] = address(h);
    }

    function invariantLocalBacking() external view {
        require(h.tag() == h.local() % 250000);
    }
}
