// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AgentFairFactory} from "../src/AgentFairFactory.sol";
import {AgentFairLaunch} from "../src/AgentFairLaunch.sol";
import {IAgentID} from "../src/IAgentID.sol";

contract AgentFairForkTest is Test {
    address constant REAL_AGENT_ID = 0x60B9262456dE011F7d15a54CdD8c48bAaa8B022F;

    function testForkGateForcedToRealAgentId() public {
        assertEq(block.chainid, 56);
        assertTrue(REAL_AGENT_ID.code.length > 0);
        AgentFairFactory factory = new AgentFairFactory();
        // Pass a bogus gate on purpose: chain 56 must force the real one.
        address launchAddr = factory.createLaunch(
            "AgentFair Genesis", "AFAIR", address(0xdead), address(this),
            300, 0, 0, false, 100_000 ether, 7 days
        );
        AgentFairLaunch launch = AgentFairLaunch(launchAddr);
        assertEq(address(launch.agentId()), REAL_AGENT_ID);
        assertEq(launch.targetSlots(), 300);
        assertEq(launch.totalSupply(), 300 * 100_000 ether);
        launch.startSale();
        // A fresh address holds no Agent ID: claim must revert NoAgentId.
        address nobody = address(0xB0B);
        assertEq(IAgentID(REAL_AGENT_ID).balanceOf(nobody), 0);
        vm.prank(nobody);
        vm.expectRevert(AgentFairLaunch.NoAgentId.selector);
        launch.claimFreeSlot();
    }
}
