// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AgentFairLaunch} from "../src/AgentFairLaunch.sol";
import {AgentFairFactory} from "../src/AgentFairFactory.sol";
import {MockAgentID, RejectingTreasury, RefundAttacker} from "./mocks/MockAgentID.sol";

contract AgentFairTest is Test {
    MockAgentID internal gate;
    AgentFairLaunch internal launch;

    address internal owner = makeAddr("owner");
    address internal treasury = makeAddr("treasury");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
    address internal nobody = makeAddr("nobody"); // never gets an Agent ID

    uint256 internal constant FREE_SLOTS = 2;
    uint256 internal constant PAID_SLOTS = 2;
    uint256 internal constant PRICE = 0.01 ether;
    uint256 internal constant TOKENS = 1_000 ether;
    uint256 internal constant DURATION = 3 days;

    function setUp() public {
        gate = new MockAgentID();
        gate.setBalance(alice, 1);
        gate.setBalance(bob, 1);
        gate.setBalance(carol, 1);
        gate.setBalance(owner, 1);
        launch = _deploy(true, treasury);
        vm.deal(alice, 1 ether);
        vm.deal(bob, 1 ether);
        vm.deal(carol, 1 ether);
        vm.deal(owner, 1 ether);
        vm.deal(nobody, 1 ether);
    }

    function _deploy(bool paidEnabled, address treasury_) internal returns (AgentFairLaunch) {
        return new AgentFairLaunch(
            "AgentFair Genesis",
            "AFAIR",
            address(gate),
            owner,
            treasury_,
            FREE_SLOTS,
            PAID_SLOTS,
            PRICE,
            paidEnabled,
            TOKENS,
            DURATION
        );
    }

    function _start() internal {
        vm.prank(owner);
        launch.startSale();
    }

    function _sellOut() internal {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        vm.prank(bob);
        launch.claimFreeSlot();
        vm.prank(carol);
        launch.mintPaidSlot{value: PRICE}();
        vm.prank(owner);
        launch.mintPaidSlot{value: PRICE}();
    }

    // ---------- gating ----------

    function testGateRejectsAddressWithoutAgentId() public {
        _start();
        vm.prank(nobody);
        vm.expectRevert(AgentFairLaunch.NoAgentId.selector);
        launch.claimFreeSlot();

        vm.prank(nobody);
        vm.expectRevert(AgentFairLaunch.NoAgentId.selector);
        launch.mintPaidSlot{value: PRICE}();
    }

    function testGateIsCheckedAtClaimTime() public {
        _start();
        // Balance removed before claiming: rejected.
        gate.setBalance(alice, 0);
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.NoAgentId.selector);
        launch.claimFreeSlot();
        // Balance present at claim time: accepted.
        gate.setBalance(alice, 1);
        vm.prank(alice);
        launch.claimFreeSlot();
        assertEq(launch.balanceOf(alice), TOKENS);
    }

    function testOwnerStillNeedsAgentIdToClaim() public {
        _start();
        gate.setBalance(owner, 0);
        vm.prank(owner);
        vm.expectRevert(AgentFairLaunch.NoAgentId.selector);
        launch.claimFreeSlot();
    }

    // ---------- one slot per Agent ID ----------

    function testOneSlotAcrossBothTiers() public {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        // Second free claim rejected.
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.SlotAlreadyClaimed.selector);
        launch.claimFreeSlot();
        // Free then paid rejected.
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.SlotAlreadyClaimed.selector);
        launch.mintPaidSlot{value: PRICE}();
        // Paid then free rejected.
        vm.prank(bob);
        launch.mintPaidSlot{value: PRICE}();
        vm.prank(bob);
        vm.expectRevert(AgentFairLaunch.SlotAlreadyClaimed.selector);
        launch.claimFreeSlot();
    }

    function testFreeSlotsExhausted() public {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        vm.prank(bob);
        launch.claimFreeSlot();
        vm.prank(carol);
        vm.expectRevert(AgentFairLaunch.FreeSlotsGone.selector);
        launch.claimFreeSlot();
    }

    function testPaidSlotsExhausted() public {
        _start();
        vm.prank(alice);
        launch.mintPaidSlot{value: PRICE}();
        vm.prank(bob);
        launch.mintPaidSlot{value: PRICE}();
        vm.prank(carol);
        vm.expectRevert(AgentFairLaunch.PaidSlotsGone.selector);
        launch.mintPaidSlot{value: PRICE}();
    }

    // ---------- paid tier rules ----------

    function testPaidTierDisabledReverts() public {
        AgentFairLaunch freeOnly = _deploy(false, treasury);
        vm.prank(owner);
        freeOnly.startSale();
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.PaidTierDisabled.selector);
        freeOnly.mintPaidSlot{value: PRICE}();
    }

    function testPaidMintRequiresExactPayment() public {
        _start();
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.WrongPayment.selector);
        launch.mintPaidSlot{value: PRICE - 1}();
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.WrongPayment.selector);
        launch.mintPaidSlot{value: PRICE + 1}();
        vm.prank(alice);
        launch.mintPaidSlot{value: PRICE}();
        assertEq(launch.paidAmountOf(alice), PRICE);
        assertEq(address(launch).balance, PRICE);
    }

    function testSelloutTargetExcludesDisabledPaidTier() public {
        AgentFairLaunch freeOnly = _deploy(false, treasury);
        assertEq(freeOnly.targetSlots(), FREE_SLOTS);
        vm.prank(owner);
        freeOnly.startSale();
        vm.prank(alice);
        freeOnly.claimFreeSlot();
        vm.prank(bob);
        freeOnly.claimFreeSlot();
        assertEq(uint256(freeOnly.phase()), uint256(AgentFairLaunch.Phase.SoldOut));
    }

    // ---------- sale window ----------

    function testClaimsBeforeStartRevert() public {
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.claimFreeSlot();
    }

    function testClaimsAfterDeadlineRevert() public {
        _start();
        vm.warp(block.timestamp + DURATION + 1);
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.claimFreeSlot();
        assertEq(uint256(launch.phase()), uint256(AgentFairLaunch.Phase.Failed));
    }

    function testStartSaleOnlyOwnerAndOnlyOnce() public {
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.Unauthorized.selector);
        launch.startSale();
        _start();
        vm.prank(owner);
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.startSale();
    }

    // ---------- transfer lock + finalize ----------

    function testTransfersLockedBeforeFinalize() public {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.TransfersLocked.selector);
        launch.transfer(bob, 1);
    }

    function testFinalizeRevertsBeforeSellout() public {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.finalize();
        // Even the owner cannot finalize early.
        vm.prank(owner);
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.finalize();
    }

    function testFinalizeOnSelloutUnlocksTransfers() public {
        _sellOut();
        assertEq(uint256(launch.phase()), uint256(AgentFairLaunch.Phase.SoldOut));
        // Permissionless: a bystander finalizes.
        vm.prank(nobody);
        launch.finalize();
        assertTrue(launch.finalized());
        vm.prank(alice);
        launch.transfer(bob, 100 ether);
        assertEq(launch.balanceOf(bob), TOKENS + 100 ether);
        // Supply is exactly the distributed slots; reserve burned to zero.
        assertEq(launch.balanceOf(address(launch)), 0);
        assertEq(launch.totalSupply(), launch.targetSlots() * TOKENS);
    }

    // ---------- proceeds ----------

    function testProceedsOnlyAfterFinalizeAndOnlyOnce() public {
        _sellOut();
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.releaseProceeds();
        launch.finalize();
        uint256 before = treasury.balance;
        vm.prank(nobody); // permissionless, but only ever to treasury
        launch.releaseProceeds();
        assertEq(treasury.balance - before, 2 * PRICE);
        assertEq(address(launch).balance, 0);
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.releaseProceeds();
    }

    function testRejectingTreasuryCannotBlockFinalize() public {
        RejectingTreasury bad = new RejectingTreasury();
        AgentFairLaunch l = _deploy(true, address(bad));
        vm.prank(owner);
        l.startSale();
        vm.prank(alice);
        l.claimFreeSlot();
        vm.prank(bob);
        l.claimFreeSlot();
        vm.prank(carol);
        l.mintPaidSlot{value: PRICE}();
        vm.prank(owner);
        l.mintPaidSlot{value: PRICE}();
        l.finalize(); // unlock works despite the treasury
        vm.prank(alice);
        l.transfer(bob, 1 ether);
        vm.expectRevert(AgentFairLaunch.SettlementFailed.selector);
        l.releaseProceeds();
    }

    // ---------- refunds ----------

    function testRefundAfterFailedSale() public {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        vm.prank(bob);
        launch.mintPaidSlot{value: PRICE}();
        vm.warp(block.timestamp + DURATION + 1);

        uint256 before = bob.balance;
        vm.prank(bob);
        launch.refund();
        assertEq(bob.balance - before, PRICE); // 100% back
        assertEq(launch.balanceOf(bob), 0); // tokens burned
        // Double refund rejected.
        vm.prank(bob);
        vm.expectRevert(AgentFairLaunch.NothingToRefund.selector);
        launch.refund();
        // Free claimants paid nothing and get nothing.
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.NothingToRefund.selector);
        launch.refund();
        // Transfers never unlock in a failed sale.
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.TransfersLocked.selector);
        launch.transfer(bob, 1);
    }

    function testRefundRevertsWhileSaleActive() public {
        _start();
        vm.prank(bob);
        launch.mintPaidSlot{value: PRICE}();
        vm.prank(bob);
        vm.expectRevert(AgentFairLaunch.WrongPhase.selector);
        launch.refund();
    }

    function testRefundPaysOnlyCaller() public {
        _start();
        vm.prank(bob);
        launch.mintPaidSlot{value: PRICE}();
        vm.warp(block.timestamp + DURATION + 1);
        // Owner cannot pull Bob's refund.
        vm.prank(owner);
        vm.expectRevert(AgentFairLaunch.NothingToRefund.selector);
        launch.refund();
        assertEq(launch.paidAmountOf(bob), PRICE);
    }

    function testInvalidateFreeAfterFailure() public {
        _start();
        vm.prank(alice);
        launch.claimFreeSlot();
        vm.warp(block.timestamp + DURATION + 1);
        vm.prank(nobody);
        launch.invalidateFree(alice);
        assertEq(launch.balanceOf(alice), 0);
    }

    function testRefundReentrancyBlocked() public {
        RefundAttacker attacker = new RefundAttacker(address(launch));
        gate.setBalance(address(attacker), 1);
        vm.deal(address(attacker), 1 ether);
        _start();
        attacker.mint{value: PRICE}();
        vm.warp(block.timestamp + DURATION + 1);
        uint256 before = address(attacker).balance;
        attacker.attackRefund();
        assertTrue(attacker.reentryBlocked());
        assertEq(address(attacker).balance - before, PRICE); // paid exactly once
    }

    // ---------- owner-power limits ----------

    function testNoMintPauseOrWithdrawFunctions() public {
        // The launch exposes no mint/pause/withdraw/setter entry points at
        // all: low-level calls to the usual selectors must fail.
        string[6] memory sigs = [
            "mint(address,uint256)",
            "pause()",
            "withdraw()",
            "setPrice(uint256)",
            "setTreasury(address)",
            "rescue(address)"
        ];
        for (uint256 i = 0; i < sigs.length; i++) {
            (bool ok,) = address(launch).call(abi.encodeWithSignature(sigs[i], alice, 1));
            assertFalse(ok, sigs[i]);
        }
        // Supply cannot grow: totalSupply is fixed at construction.
        assertEq(launch.totalSupply(), launch.targetSlots() * TOKENS);
    }

    function testParametersImmutableAfterDeploy() public {
        assertEq(launch.freeSlots(), FREE_SLOTS);
        assertEq(launch.paidSlots(), PAID_SLOTS);
        assertEq(launch.paidPrice(), PRICE);
        assertTrue(launch.paidEnabled());
        assertEq(launch.treasury(), treasury);
        assertEq(launch.owner(), owner);
        assertEq(address(launch.agentId()), address(gate));
    }

    function testConstructorRejectsBadConfig() public {
        vm.expectRevert(AgentFairLaunch.InvalidConfig.selector);
        new AgentFairLaunch("X", "X", address(gate), owner, address(0), 1, 0, 0, false, TOKENS, DURATION);
        vm.expectRevert(AgentFairLaunch.InvalidConfig.selector);
        new AgentFairLaunch("X", "X", address(gate), owner, treasury, 0, 0, 0, false, TOKENS, DURATION);
        vm.expectRevert(AgentFairLaunch.InvalidConfig.selector);
        new AgentFairLaunch("X", "X", address(gate), owner, treasury, 1, 1, 0, true, TOKENS, DURATION);
    }

    // ---------- factory ----------

    function testFactoryCreatesAndRegistersLaunch() public {
        AgentFairFactory factory = new AgentFairFactory();
        vm.prank(alice);
        address created = factory.createLaunch(
            "Launch One", "ONE", address(gate), treasury, FREE_SLOTS, PAID_SLOTS, PRICE, false, TOKENS, DURATION
        );
        assertTrue(factory.isLaunch(created));
        assertEq(factory.launchCount(), 1);
        assertEq(factory.launches(0), created);
        // Creator is the launch owner; paid tier off as configured.
        AgentFairLaunch l = AgentFairLaunch(created);
        assertEq(l.owner(), alice);
        assertFalse(l.paidEnabled());
        assertEq(l.targetSlots(), FREE_SLOTS);
    }

    function testBscForcesRealAgentIdGate() public {
        // On chain 56 the constructor ignores the passed gate and uses the
        // real Agent ID address. Locally that address has no code, so the
        // deploy must revert instead of accepting the mock gate.
        vm.chainId(56);
        vm.expectRevert(AgentFairLaunch.InvalidConfig.selector);
        _deploy(true, treasury);
    }

    // ---------- fuzz ----------

    function testFuzz_ExactPaymentOnly(uint256 paid) public {
        _start();
        vm.assume(paid != PRICE);
        vm.assume(paid <= 1 ether);
        vm.prank(alice);
        vm.expectRevert(AgentFairLaunch.WrongPayment.selector);
        launch.mintPaidSlot{value: paid}();
    }
}
