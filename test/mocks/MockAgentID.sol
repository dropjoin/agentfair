// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Test-only stand-in for the Agent ID NFT gate. Real Agent IDs are
/// non-transferable; the mock simply lets tests set balances directly.
contract MockAgentID {
    mapping(address => uint256) private _balances;

    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    function setBalance(address account, uint256 amount) external {
        _balances[account] = amount;
    }
}

/// @notice Treasury that rejects BNB, to prove finalize cannot be blocked.
contract RejectingTreasury {
    receive() external payable {
        revert("no");
    }
}

/// @notice Paid slot holder that tries to re-enter refund().
contract RefundAttacker {
    AgentFairLaunchLike public launch;
    bool public reentryBlocked;

    constructor(address launch_) {
        launch = AgentFairLaunchLike(launch_);
    }

    function mint() external payable {
        launch.mintPaidSlot{value: msg.value}();
    }

    function attackRefund() external {
        launch.refund();
    }

    receive() external payable {
        try launch.refund() {
            reentryBlocked = false;
        } catch {
            reentryBlocked = true;
        }
    }
}

interface AgentFairLaunchLike {
    function mintPaidSlot() external payable;
    function refund() external;
}
