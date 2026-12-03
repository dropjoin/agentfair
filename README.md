# AgentFair

A fair-launch launchpad for BNB Chain where one Agent ID gets exactly one
mint slot. AgentFair exists because Agent ID-gated mints kept running into
the same problem: without an identity gate, one buyer with many wallets
takes the whole sale. AgentFair makes the gate the product. Every slot
claim checks `balanceOf` on the Agent ID NFT on-chain, every address can
claim at most one slot per launch, and the sale either sells out and
unlocks transfers or fails and refunds paid slots in full.

Built for the Binance Wallet x BNB Chain Agent ID Hackathon (Innovation
Award). Submitted 3 Dec 2026. The genesis launch sold out at 300/300
Agent ID claimants on 4 Dec 2026 and is finalized on-chain.

## How a launch works

1. A creator deploys a launch through `AgentFairFactory` with fixed
   parameters: free slots, optional paid slots and price in BNB, tokens per
   slot, and a sale duration. Parameters are immutable after deployment.
2. The launch owner opens the sale with `startSale()`. That is the owner's
   only privileged action, and it can be called once.
3. Agent ID holders claim one slot each. Free slots cost nothing. Paid
   slots cost exactly the configured price and exist only on launches
   deployed with the paid tier enabled. The genesis launch ships with the
   paid tier disabled.
4. If every enabled slot is claimed, anyone can call `finalize()` to unlock
   transfers. Sale proceeds are then released to the treasury.
5. If the deadline passes without a sell-out, paid slot holders reclaim
   100% of what they paid. Tokens from a failed sale never unlock.

## Owner powers (complete list)

- `startSale()` once. Nothing else.
- No mint function. Supply is fixed at construction.
- No pause, no blacklist, no tax, no price or slot changes.
- No treasury access before a successful finalize, and proceeds can only
  go to the treasury address fixed at construction.

See `AUDIT.md` for the full self-audit with reproducing tests.

## Contracts

- `src/AgentFairLaunch.sol` — one launch: ERC-20 token plus sale logic.
- `src/AgentFairFactory.sol` — deploys launches, keeps a public registry.
- `src/IAgentID.sol` — minimal `balanceOf` view of the Agent ID NFT.

On BNB Chain mainnet the launch contract forces the Agent ID gate to the
real Agent ID NFT (`0x60b9262456de011f7d15a54cdd8c48baaa8b022f`) regardless
of the address passed at deployment.

Run the tests:

```
forge test
```

28 tests cover the Agent ID gate, one-slot enforcement, the paid tier,
finalize, refunds, proceeds, reentrancy, and owner-power limits.

## Site

`site/` is a static launchpad UI (bright white, left sidebar, 3-column sale
cards with countdown, claimed-slot progress, and price). The genesis card
reads live sale state from BNB Chain and its Claim Slot button connects a
wallet, checks the Agent ID gate and one-slot rule, then sends
`claimFreeSlot()` to the genesis contract. The other cards are preview
listings only.

## Build journal

- 2026-11-19 — Hackathon research and concept pick: Agent ID-gated fair
  launchpad, one Agent ID = one slot, reusing the share-mint design proven
  in earlier BSC launches. Design direction approved the same day (bright
  launchpad dashboard, sidebar plus sale cards). Name picked: AgentFair.
- 2026-11-30 — Build restart. Contracts written and tested locally
  (28/28 Foundry tests passing), self-audit completed (`AUDIT.md`), site
  built with preview data. Nothing deployed. The paid tier is implemented
  but disabled for the genesis launch; enabling any paid sale needs a
  separate decision.
- 2026-12-02 — BSC fork test re-verified the chain-56 gate against the
  real Agent ID contract (forced gate, non-holder claim reverts). Factory
  deployed via CREATE2 (tx
  `0x8aea0ec1eb301a7758c06a10e39fe1aba36c2daa5f69b0f178595853c7c2319d`),
  genesis launch created (tx
  `0xfc5b5a6c09e8e974f5b050db757862fd0fa73ab8e51f057e9f2ad614610eed49`),
  sale started (tx
  `0xd29b39eceb1330b298172360bec31957f16bd13f091d000c05be4525f73fdac5`).
  Both contracts Sourcify exact-match verified. The site claim flow was
  wired to the live genesis contract the same day.
- 2026-12-03 — Native BscScan verification confirmed for both contracts
  (Source Code Verified / Exact Match). Demo video published at
  https://youtu.be/Omvkwnq3U-Y. AgentFair submitted to the Binance Agent
  ID Hackathon Project Submission Form; Binance showed the survey as
  completed with an Edit Response option.
- 2026-12-04 — Genesis launch sold out at 300/300 Agent ID claimants.
  On-chain checks show `claimedTotal = 300`, `slotsRemaining = 0`, and
  `finalized = true`.

## Honest scope

- Deployed on BNB Chain mainnet 2026-12-02: factory
  `0x55b8c41fb11697cCa1F9098E6B27506360742F3A`, genesis launch
  `0x3Dc5f5F9453d447a945BA3c763a369B8A0264b7e` (300 free slots, 100,000
  AFAIR per slot, 7-day sale, paid tier disabled). Source verified on
  BscScan (Source Code Verified / Exact Match) and Sourcify. Submitted
  2026-12-03. Genesis sold out 300/300 on 2026-12-04 and is finalized.
  The site reads the genesis sale state live; other cards remain labeled
  preview listings.
- The self-audit is by the builder. It is not an independent audit.
- Sybil resistance depends on Agent ID issuance being one per verified
  user. The contract enforces one slot per address and cannot see beyond
  that.
- AgentFair makes no promise about token value. A slot is a slot; what a
  launched token does after finalize is up to its market, and crypto is
  risky. Do your own research.

## Deploy checklist (done 2026-12-02, submitted 2026-12-03)

Deployment happens only after the project owner decides on gas BNB and
approves the launch parameters. In order:

1. Re-verify the chain-56 Agent ID gate against the real contract on a BSC
   fork test.
2. Decide genesis launch parameters (free slots, tokens per slot, sale
   duration; paid tier stays disabled unless explicitly approved).
3. Deploy `AgentFairFactory` and the genesis launch on BNB Chain mainnet.
4. Verify source on BscScan and publish this repo publicly.
5. Point `site/app.js` config at the deployed addresses, replace preview
   data with on-chain reads, and deploy the site.
6. Submit to the hackathon before 9 Dec 2026, 15:00 WIB, then drive real
   Agent ID holders to interact during the submission period.

## License

MIT
