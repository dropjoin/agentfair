# AgentFair self-audit — 2026-11-30

Scope: `src/AgentFairLaunch.sol`, `src/AgentFairFactory.sol`, `src/IAgentID.sol`.
Method: line-by-line review plus reproducing Foundry tests for every claim below.
Test run: `forge test` — 28 passed, 0 failed (solc 0.8.24, optimizer 200 runs).
This is a self-audit by the builder, not an independent audit. It does not
replace an external review before any mainnet deploy with real funds.

## Owner powers — complete list

| Power | Where | Limit | Proof |
| --- | --- | --- | --- |
| Open the sale window once | `startSale()` | Owner only, callable once, deadline fixed at that moment | `testStartSaleOnlyOwnerAndOnlyOnce` |
| Everything else | — | No mint, no pause, no withdraw, no setters, no early finalize, no refund of other people's money | `testNoMintPauseOrWithdrawFunctions`, `testFinalizeRevertsBeforeSellout`, `testRefundPaysOnlyCaller`, `testParametersImmutableAfterDeploy` |

The owner is also bound by the same rules as everyone else: claiming a slot
requires holding an Agent ID (`testOwnerStillNeedsAgentIdToClaim`), and the
owner gets at most one slot (`testOneSlotAcrossBothTiers`).

## Sale rules and their proofs

- **Agent ID gate.** Claims require `balanceOf > 0` on the Agent ID NFT at
  claim time. Proof: `testGateRejectsAddressWithoutAgentId`,
  `testGateIsCheckedAtClaimTime`. On BNB Chain mainnet (chain id 56) the
  constructor ignores any passed gate address and forces the real Agent ID
  contract, so a deployer cannot substitute a fake gate. Proof:
  `testBscForcesRealAgentIdGate` (deploy on chain 56 reverts locally because
  the real address has no code in the test environment, proving the mock was
  not accepted).
- **One slot per address per launch, across both tiers.** Proof:
  `testOneSlotAcrossBothTiers`, `testFreeSlotsExhausted`,
  `testPaidSlotsExhausted`.
- **Paid tier is opt-in at construction and immutable.** A launch deployed
  with `paidEnabled = false` can never sell paid slots. Proof:
  `testPaidTierDisabledReverts`, `testSelloutTargetExcludesDisabledPaidTier`.
  Exact payment only, no over/underpay. Proof:
  `testPaidMintRequiresExactPayment`, `testFuzz_ExactPaymentOnly` (256 runs).
- **Fixed supply.** Total supply is minted once to the contract reserve at
  construction; claims only move tokens out of the reserve. Proof:
  `testNoMintPauseOrWithdrawFunctions` (supply assertion),
  `testFinalizeOnSelloutUnlocksTransfers` (reserve ends at zero).
- **Transfer lock.** No transfer, including `transferFrom`, works before
  finalize. Proof: `testTransfersLockedBeforeFinalize`,
  `testRefundAfterFailedSale` (lock persists after failure).
- **Finalize only on sell-out, permissionless.** Proof:
  `testFinalizeRevertsBeforeSellout`, `testFinalizeOnSelloutUnlocksTransfers`.
- **Proceeds only after finalize, only once, only to the immutable
  treasury.** Proof: `testProceedsOnlyAfterFinalizeAndOnlyOnce`. Finalize
  and proceeds release are separate calls, so a treasury that rejects BNB
  cannot block the transfer unlock. Proof:
  `testRejectingTreasuryCannotBlockFinalize`.
- **Failed sale refunds 100%.** After the deadline without a sell-out, paid
  holders reclaim exactly what they paid; their tokens burn in the same
  call; double refunds revert. Proof: `testRefundAfterFailedSale`,
  `testRefundRevertsWhileSaleActive`. Free slots in a failed sale never
  unlock and can be burned as cleanup. Proof:
  `testInvalidateFreeAfterFailure`.
- **Reentrancy.** All state-changing entry points are `nonReentrant`, and
  `refund()` zeroes the recorded payment before sending BNB. Proof:
  `testRefundReentrancyBlocked` (attacker contract re-entering `refund()`
  is paid exactly once).
- **Sale window.** Claims before start and after the deadline revert.
  Proof: `testClaimsBeforeStartRevert`, `testClaimsAfterDeadlineRevert`.
- **Bad configs rejected at construction** (zero treasury, zero target,
  paid tier without price). Proof: `testConstructorRejectsBadConfig`.

## Trust assumptions (stated plainly)

1. **Agent ID issuance.** Sybil resistance rests on the Agent ID NFT being
   issued one per verified user and non-transferable. AgentFair enforces
   one slot per address; if one person controlled several Agent IDs on
   several addresses, the contract cannot see that. This is the same
   assumption every Agent ID-gated product makes.
2. **Owner starts the sale.** If the owner never calls `startSale()`, no
   sale happens and no funds are at risk, because claims are impossible
   before the start. The owner cannot start twice or extend the deadline.
3. **Treasury can receive BNB.** If the treasury rejects BNB, proceeds stay
   in the launch contract after finalize; transfers still unlock. Choose a
   treasury address that can receive BNB.
4. **Stray BNB.** `releaseProceeds()` sends the contract's whole BNB
   balance to the treasury. BNB forced in by `selfdestruct` would be swept
   along; plain transfers to the contract revert (there is no `receive()`).
5. **Factory is permissionless.** Anyone can create a launch, including
   copycats. The registry is informational; the website must only list
   launches the team has verified.
6. **First-come free slots.** Free slots go to whoever claims first. There
   is no fairness mechanism beyond one slot per Agent ID.

## Findings during this audit

- No unsafe owner powers found; the one-shot `startSale()` is the entire
  privileged surface.
- One design change was made during the audit: proceeds release was split
  from `finalize()` so a BNB-rejecting treasury cannot brick the transfer
  unlock (covered by `testRejectingTreasuryCannotBlockFinalize`).
- Refund burns exactly `tokensPerSlot`. This is safe because transfers are
  locked before finalize, so a paid holder's balance cannot differ from
  `tokensPerSlot` at refund time.
- Remaining known limitation: the chain-56 gate forcing is proven by
  rejection behavior locally; it should be re-verified against the real
  Agent ID contract on a BSC fork before mainnet deploy.
