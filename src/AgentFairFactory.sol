// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AgentFairLaunch} from "./AgentFairLaunch.sol";

/// @title AgentFairFactory
/// @notice Deploys AgentFairLaunch sales and keeps a public registry of them.
/// The factory has no owner and no privileged functions: anyone can create a
/// launch, and the creator becomes that launch's owner (whose only power is
/// starting the sale once). The factory never holds funds.
contract AgentFairFactory {
    address[] public launches;
    mapping(address => bool) public isLaunch;

    event LaunchCreated(
        address indexed launch, address indexed creator, string name, string symbol, uint256 targetSlots
    );

    function createLaunch(
        string memory name_,
        string memory symbol_,
        address agentId_,
        address treasury_,
        uint256 freeSlots_,
        uint256 paidSlots_,
        uint256 paidPrice_,
        bool paidEnabled_,
        uint256 tokensPerSlot_,
        uint256 saleDuration_
    ) external returns (address launch) {
        AgentFairLaunch deployed = new AgentFairLaunch(
            name_,
            symbol_,
            agentId_,
            msg.sender,
            treasury_,
            freeSlots_,
            paidSlots_,
            paidPrice_,
            paidEnabled_,
            tokensPerSlot_,
            saleDuration_
        );
        launch = address(deployed);
        launches.push(launch);
        isLaunch[launch] = true;
        emit LaunchCreated(launch, msg.sender, name_, symbol_, deployed.targetSlots());
    }

    function launchCount() external view returns (uint256) {
        return launches.length;
    }
}
