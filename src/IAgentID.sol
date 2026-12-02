// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal view of the SPACE ID Agent ID NFT (ERC-721, non-transferable).
/// AgentFair only ever reads `balanceOf` as an access gate. It never looks up
/// other people's wallets by name and never moves Agent IDs.
interface IAgentID {
    function balanceOf(address owner) external view returns (uint256);
}
