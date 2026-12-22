// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;
import {Hints, Hop} from "../../src/interfaces/ZEAL2Interfaces.sol";

// Test instrumentation only. No transferable assets or protocol authority.
contract Probe {
    uint256 transient phase;
    uint256 transient mark;
    uint256 public free;
    uint256 public due;
    uint256 public progress;
    uint256 public route;
    bool private enabled;
    event Credit(uint256 amount);

    function configure(bool on, bool existing) external {
        free = 100 ether;
        due = existing ? 1 ether : 0;
        enabled = on;
    }

    function child() external {
        require(phase == 1);
        phase = 2;
        revert("rollback");
    }

    function cycle() external {
        require(mark == 0 && phase == 0);
        phase = 1;
        try this.child() {
            revert();
        }
        catch (bytes memory reason) {
            require(keccak256(reason) == keccak256(abi.encodeWithSignature("Error(string)", "rollback")));
        }
        require(phase == 1);
        phase = 0;
        mark = 1;
        this.again();
    }

    function again() external view {
        require(phase == 0 && mark == 1);
    }

    function routed() external {
        ++route;
        attempt();
        ++route;
    }

    function processPOL() external {
        attempt();
    }

    function processPOLWithHints(Hints calldata hints) external {
        require(hints.assets.length == 0);
        attempt();
    }

    function attempt() private {
        if (!enabled || gasleft() < 150000) return;
        try this.job{gas: 110000}() {} catch {}
    }

    function job() external {
        require(msg.sender == address(this) && mark == 0);
        mark = 1;
        ++progress;
        uint256 q = 99000 * tx.gasprice;
        free -= q;
        due += q;
        emit Credit(q);
    }
}

contract ProbeTest {
    function testRollbackAndReuse() external {
        new Probe().cycle();
    }

    function testParentSurvivesLowGas() external {
        Probe p = new Probe();
        p.configure(true, false);
        p.routed{gas: 80000}();
        require(p.route() == 2 && p.progress() == 0 && p.due() == 0);
    }

    function testOneMark() external {
        Probe p = new Probe();
        p.configure(true, false);
        p.processPOL();
        p.processPOLWithHints(Hints(new address[](0), new Hop[][](0)));
        require(p.progress() == 1);
    }
}
