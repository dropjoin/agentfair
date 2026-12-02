// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IAgentID} from "./IAgentID.sol";

/// @title AgentFairLaunch
/// @notice One fair-launch sale where one Agent ID gets exactly one mint slot.
///
/// Design (forked in spirit from the proven JAGENT-model share-mint template,
/// simplified to the minimum surface that can be audited line by line):
/// - The token is this contract. Total supply is fixed at construction and
///   minted once, to this contract's own reserve. There is no mint function.
/// - A slot is claimed by an address that holds an Agent ID at claim time
///   (`balanceOf > 0` on the Agent ID NFT). Each address can claim at most
///   one slot per launch, across both tiers.
/// - Free tier: `freeSlots` slots at no cost. Paid tier: `paidSlots` slots at
///   `paidPrice` wei in BNB, but only when `paidEnabled` was set at
///   construction. The flag is immutable, so a launch deployed with the paid
///   tier off can never have it switched on later.
/// - The sale sells out when every enabled slot is claimed. Anyone may then
///   call `finalize()`, which unlocks transfers. Sale proceeds (the BNB paid
///   in) can then be released to the treasury with `releaseProceeds()`.
/// - If the deadline passes without a sell-out, the sale has failed: paid
///   slot holders reclaim 100% of what they paid with `refund()`, and their
///   tokens are burned. Free slots in a failed sale never unlock and can be
///   cleaned up with `invalidateFree()`.
/// - Transfers are locked until finalize. No tax, no blacklist, no pause.
///
/// Owner powers (complete list, also in README.md and AUDIT.md):
/// - `startSale()` once, to open the sale window. Nothing else. The owner
///   cannot mint, pause, change prices or slots, move funds, or finalize
///   early. All sale parameters are immutable after construction.
contract AgentFairLaunch is ERC20, ReentrancyGuard {
    /// @notice SPACE ID Agent ID NFT on BNB Chain mainnet (chain id 56).
    address public constant AGENT_ID_BSC = 0x60B9262456dE011F7d15a54CdD8c48bAaa8B022F;

    IAgentID public immutable agentId;
    address public immutable owner;
    address public immutable treasury;

    uint256 public immutable freeSlots;
    uint256 public immutable paidSlots;
    uint256 public immutable paidPrice; // wei per paid slot
    bool public immutable paidEnabled;
    uint256 public immutable tokensPerSlot;
    uint256 public immutable saleDuration; // seconds, counted from startSale()
    /// @notice Slots that must be claimed for a sell-out. Paid slots count
    /// only when the paid tier is enabled.
    uint256 public immutable targetSlots;

    uint256 public startedAt;
    uint256 public saleEndsAt;
    uint256 public freeClaimed;
    uint256 public paidSold;
    bool public finalized;
    bool public proceedsReleased;

    mapping(address => bool) public slotClaimed;
    mapping(address => bool) public freeSlotOf;
    mapping(address => uint256) public paidAmountOf;

    enum Phase {
        Pending,
        Active,
        SoldOut,
        Finalized,
        Failed
    }

    error Unauthorized();
    error InvalidConfig();
    error WrongPhase();
    error NoAgentId();
    error SlotAlreadyClaimed();
    error FreeSlotsGone();
    error PaidSlotsGone();
    error PaidTierDisabled();
    error WrongPayment();
    error NothingToRefund();
    error SettlementFailed();
    error TransfersLocked();

    event SaleStarted(uint256 saleEndsAt);
    event FreeSlotClaimed(address indexed claimant);
    event PaidSlotMinted(address indexed payer, uint256 amount);
    event Finalized(uint256 claimedTotal);
    event ProceedsReleased(address indexed treasury, uint256 amount);
    event Refunded(address indexed payer, uint256 amount);
    event FreeInvalidated(address indexed claimant, uint256 amount);

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(
        string memory name_,
        string memory symbol_,
        address agentId_,
        address owner_,
        address treasury_,
        uint256 freeSlots_,
        uint256 paidSlots_,
        uint256 paidPrice_,
        bool paidEnabled_,
        uint256 tokensPerSlot_,
        uint256 saleDuration_
    ) ERC20(name_, symbol_) {
        // On BNB Chain mainnet the gate is always the real Agent ID NFT,
        // whatever address the deployer passes. Elsewhere (tests) the given
        // gate is used so the logic can be exercised against a mock.
        address gate = block.chainid == 56 ? AGENT_ID_BSC : agentId_;
        if (
            gate.code.length == 0 || owner_ == address(0) || treasury_ == address(0)
                || treasury_ == address(this) || tokensPerSlot_ == 0 || saleDuration_ == 0
        ) revert InvalidConfig();
        if (paidEnabled_ && (paidSlots_ == 0 || paidPrice_ == 0)) revert InvalidConfig();

        uint256 target = freeSlots_ + (paidEnabled_ ? paidSlots_ : 0);
        if (target == 0) revert InvalidConfig();

        agentId = IAgentID(gate);
        owner = owner_;
        treasury = treasury_;
        freeSlots = freeSlots_;
        paidSlots = paidSlots_;
        paidPrice = paidPrice_;
        paidEnabled = paidEnabled_;
        tokensPerSlot = tokensPerSlot_;
        saleDuration = saleDuration_;
        targetSlots = target;

        // Fixed supply, minted once into this contract's reserve. Slot claims
        // distribute from the reserve; nothing can ever mint more.
        super._update(address(0), address(this), target * tokensPerSlot_);
    }

    /// @notice The only owner action in the contract: open the sale window.
    /// Can be called once. The deadline is fixed at this moment.
    function startSale() external onlyOwner {
        if (startedAt != 0) revert WrongPhase();
        startedAt = block.timestamp;
        saleEndsAt = block.timestamp + saleDuration;
        emit SaleStarted(saleEndsAt);
    }

    function phase() public view returns (Phase) {
        if (finalized) return Phase.Finalized;
        if (startedAt == 0) return Phase.Pending;
        if (claimedTotal() == targetSlots) return Phase.SoldOut;
        if (block.timestamp > saleEndsAt) return Phase.Failed;
        return Phase.Active;
    }

    function claimedTotal() public view returns (uint256) {
        return freeClaimed + paidSold;
    }

    function slotsRemaining() public view returns (uint256) {
        return targetSlots - claimedTotal();
    }

    /// @notice Everything the launchpad UI needs in one call.
    function info()
        external
        view
        returns (
            Phase phase_,
            uint256 freeClaimed_,
            uint256 freeSlots_,
            uint256 paidSold_,
            uint256 paidSlots_,
            bool paidEnabled_,
            uint256 paidPrice_,
            uint256 saleEndsAt_,
            bool finalized_
        )
    {
        return (
            phase(),
            freeClaimed,
            freeSlots,
            paidSold,
            paidSlots,
            paidEnabled,
            paidPrice,
            saleEndsAt,
            finalized
        );
    }

    /// @notice Claim one free slot. Requires holding an Agent ID right now.
    function claimFreeSlot() external nonReentrant {
        if (phase() != Phase.Active) revert WrongPhase();
        _requireAgentId(msg.sender);
        if (slotClaimed[msg.sender]) revert SlotAlreadyClaimed();
        if (freeClaimed >= freeSlots) revert FreeSlotsGone();

        slotClaimed[msg.sender] = true;
        freeSlotOf[msg.sender] = true;
        ++freeClaimed;
        super._update(address(this), msg.sender, tokensPerSlot);
        emit FreeSlotClaimed(msg.sender);
    }

    /// @notice Mint one paid slot for exactly `paidPrice` wei. Only works on
    /// launches constructed with the paid tier enabled.
    function mintPaidSlot() external payable nonReentrant {
        if (phase() != Phase.Active) revert WrongPhase();
        if (!paidEnabled) revert PaidTierDisabled();
        if (msg.value != paidPrice) revert WrongPayment();
        _requireAgentId(msg.sender);
        if (slotClaimed[msg.sender]) revert SlotAlreadyClaimed();
        if (paidSold >= paidSlots) revert PaidSlotsGone();

        slotClaimed[msg.sender] = true;
        paidAmountOf[msg.sender] = paidPrice;
        ++paidSold;
        super._update(address(this), msg.sender, tokensPerSlot);
        emit PaidSlotMinted(msg.sender, paidPrice);
    }

    /// @notice Unlock transfers after a sell-out. Permissionless: the outcome
    /// is fully determined by on-chain state, so anyone may trigger it.
    /// Proceeds are released separately so a treasury that cannot receive BNB
    /// can never block the unlock.
    function finalize() external nonReentrant {
        if (phase() != Phase.SoldOut) revert WrongPhase();
        finalized = true;
        uint256 leftover = balanceOf(address(this));
        if (leftover != 0) super._update(address(this), address(0), leftover);
        emit Finalized(claimedTotal());
    }

    /// @notice Send the sale proceeds to the treasury. Only after finalize,
    /// only once, only to the immutable treasury address. Permissionless.
    function releaseProceeds() external nonReentrant {
        if (!finalized || proceedsReleased) revert WrongPhase();
        proceedsReleased = true;
        uint256 amount = address(this).balance;
        if (amount != 0) {
            (bool ok,) = treasury.call{value: amount}("");
            if (!ok) revert SettlementFailed();
        }
        emit ProceedsReleased(treasury, amount);
    }

    /// @notice Failed sale: reclaim 100% of the paid slot price. The slot's
    /// tokens are burned in the same call. Pays only the caller, only their
    /// own recorded payment.
    function refund() external nonReentrant {
        if (phase() != Phase.Failed) revert WrongPhase();
        uint256 amount = paidAmountOf[msg.sender];
        if (amount == 0) revert NothingToRefund();
        paidAmountOf[msg.sender] = 0;
        super._update(msg.sender, address(0), tokensPerSlot);
        (bool ok,) = msg.sender.call{value: amount}("");
        if (!ok) revert SettlementFailed();
        emit Refunded(msg.sender, amount);
    }

    /// @notice Failed sale cleanup: burn a free slot's locked tokens.
    /// Permissionless; free slots paid nothing, so nothing is owed back.
    function invalidateFree(address claimant) external nonReentrant {
        if (phase() != Phase.Failed) revert WrongPhase();
        if (!freeSlotOf[claimant]) revert NothingToRefund();
        freeSlotOf[claimant] = false;
        super._update(claimant, address(0), tokensPerSlot);
        emit FreeInvalidated(claimant, tokensPerSlot);
    }

    function _requireAgentId(address account) private view {
        if (agentId.balanceOf(account) == 0) revert NoAgentId();
    }

    /// @dev Transfers stay locked until finalize. Internal reserve moves use
    /// `super._update` directly and are the only balance changes possible
    /// before then.
    function _update(address from, address to, uint256 amount) internal override {
        if (!finalized && amount != 0) revert TransfersLocked();
        super._update(from, to, amount);
    }
}
