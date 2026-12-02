"use strict";

/* ==========================================================================
   AgentFair — preview site script
   Contracts are NOT deployed yet. Everything rendered here is preview data.
   Buttons never fake a mint: they only show a "not deployed yet" notice.
   ========================================================================== */

/* --------------------------------------------------------------------------
   CONFIG — fill in real addresses after deployment.
   factory:  AgentFair sale factory (placeholder until deploy)
   agentId:  Agent ID token contract used for the one-slot eligibility gate
   -------------------------------------------------------------------------- */
const CONTRACTS = {
  factory: "0x55b8c41fb11697cCa1F9098E6B27506360742F3A",
  genesisLaunch: "0x3Dc5f5F9453d447a945BA3c763a369B8A0264b7e",
  agentId: "0x60b9262456de011f7d15a54cdd8c48baaa8b022f",
  rpc: "https://bsc-dataseed.binance.org"
};

/* --------------------------------------------------------------------------
   On-chain reads (stub — not wired up yet)

   After deployment, replace the body of readSaleState() with real contract
   reads against CONTRACTS.factory / each sale contract, for example:
     - claimed slots:  sale.claimedSlots()          -> fills the progress bar
     - total slots:    sale.totalSlots()            -> fills the progress bar
     - deadline:       sale.deadline()              -> drives the countdown
     - eligibility:    agentId.balanceOf(wallet)    -> the one-slot gate;
                       a wallet holding an Agent ID may claim at most once
     - already claimed: sale.hasClaimed(agentIdId)  -> disables the button
   Until then this returns null and the page renders preview data only.
   -------------------------------------------------------------------------- */
async function readSaleState(saleAddress) {
  // Live read of AgentFairLaunch.info() via a public BSC RPC.
  try {
    const res = await fetch(CONTRACTS.rpc, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "eth_call",
        params: [{ to: saleAddress, data: "0x370158ea" }, "latest"] })
    });
    const json = await res.json();
    const hex = (json.result || "").replace(/^0x/, "");
    if (hex.length < 64 * 9) return null;
    const word = (i) => BigInt("0x" + hex.slice(i * 64, (i + 1) * 64));
    return {
      phase: Number(word(0)),
      freeClaimed: Number(word(1)),
      freeSlots: Number(word(2)),
      saleEndsAt: Number(word(7)) * 1000
    };
  } catch (e) { return null; }
}

/* --------------------------------------------------------------------------
   Preview launch data (sample values only — contracts not deployed yet)
   Times are offsets from page load so countdowns stay live in the preview.
   Replace this array with readSaleState() results after deployment.
   -------------------------------------------------------------------------- */
const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const NOW = Date.now();

const LAUNCHES = [
  {
    id: "genesis",
    name: "AgentFair Genesis",
    ticker: "AFAIR",
    line: "Live genesis launch on BNB Chain: one free slot per Agent ID, paid tier disabled.",
    status: "Live",
    claimedSlots: 0,
    totalSlots: 300,
    priceLabel: "Free slot",
    paid: false,
    deadline: 1796787384 * 1000,
    contract: "0x3Dc5f5F9453d447a945BA3c763a369B8A0264b7e",
    live: true
  },
  {
    id: "preview-harbor",
    name: "Harbor Registry",
    ticker: "HBR",
    line: "Preview listing: on-chain registry launch with equal slot terms.",
    status: "Live",
    claimedSlots: 860,
    totalSlots: 2000,
    priceLabel: "0.01 BNB",
    paid: true,
    deadline: NOW + 1 * DAY + 3 * HOUR,
    contract: "0x0000...0000"
  },
  {
    id: "preview-meadow",
    name: "Meadow Compute",
    ticker: "MDW",
    line: "Preview listing: compute network launch, opening soon.",
    status: "Upcoming",
    claimedSlots: 0,
    totalSlots: 2500,
    priceLabel: "Free slot",
    paid: false,
    deadline: NOW + 4 * DAY + 5 * HOUR,
    contract: "0x0000...0000"
  },
  {
    id: "preview-signal",
    name: "Signal Mesh",
    ticker: "SGM",
    line: "Preview listing: messaging mesh launch with one slot per Agent ID.",
    status: "Live",
    claimedSlots: 2710,
    totalSlots: 4000,
    priceLabel: "0.01 BNB",
    paid: true,
    deadline: NOW + 9 * HOUR,
    contract: "0x0000...0000"
  },
  {
    id: "preview-quarry",
    name: "Quarry Storage",
    ticker: "QRY",
    line: "Preview listing: storage launch that filled every slot.",
    status: "Sold out",
    claimedSlots: 1500,
    totalSlots: 1500,
    priceLabel: "Free slot",
    paid: false,
    deadline: NOW + 6 * HOUR,
    contract: "0x0000...0000"
  },
  {
    id: "preview-lantern",
    name: "Lantern Markets",
    ticker: "LNT",
    line: "Preview listing: a finished launch shown for layout reference.",
    status: "Ended",
    claimedSlots: 980,
    totalSlots: 3000,
    priceLabel: "0.01 BNB",
    paid: true,
    deadline: NOW - 2 * HOUR,
    contract: "0x0000...0000"
  }
];

/* --------------------------------------------------------------------------
   Helpers
   -------------------------------------------------------------------------- */
const grid = document.getElementById("sale-grid");
const notice = document.getElementById("notice");
const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

function formatNumber(n) {
  return n.toLocaleString("en-US");
}

function statusChipClass(status) {
  switch (status) {
    case "Live": return "status-chip status-chip--live";
    case "Upcoming": return "status-chip status-chip--upcoming";
    case "Sold out": return "status-chip status-chip--soldout";
    case "Ended": return "status-chip status-chip--ended";
    default: return "status-chip";
  }
}

function countdownLabel(launch, now) {
  const diff = launch.deadline - now;
  if (launch.status === "Ended" || diff <= 0) return "Ended";
  const totalSeconds = Math.floor(diff / 1000);
  const days = Math.floor(totalSeconds / 86400);
  const hours = Math.floor((totalSeconds % 86400) / 3600);
  const minutes = Math.floor((totalSeconds % 3600) / 60);
  const seconds = totalSeconds % 60;
  const pad = (v) => String(v).padStart(2, "0");
  const clock = days > 0
    ? days + "d " + pad(hours) + "h " + pad(minutes) + "m " + pad(seconds) + "s"
    : pad(hours) + "h " + pad(minutes) + "m " + pad(seconds) + "s";
  return launch.status === "Upcoming" ? "Opens in " + clock : "Ends in " + clock;
}

function showNotDeployedNotice(launch) {
  // Never fake a successful mint: contracts are not deployed yet.
  notice.hidden = false;
  notice.textContent =
    "Contracts are not deployed yet, so no slot was claimed for " +
    launch.name + " (" + launch.ticker + "). " +
    "This is preview data only. The factory address in the config is still the placeholder " +
    CONTRACTS.factory + ".";
  notice.scrollIntoView({ behavior: reduceMotion ? "auto" : "smooth", block: "nearest" });
}

/* --------------------------------------------------------------------------
   Card rendering
   -------------------------------------------------------------------------- */
function renderCards() {
  grid.textContent = "";

  LAUNCHES.forEach((launch) => {
    const card = document.createElement("article");
    card.className = "sale-card";
    card.setAttribute("aria-labelledby", launch.id + "-name");

    const pct = launch.totalSlots > 0
      ? Math.min(100, Math.round((launch.claimedSlots / launch.totalSlots) * 100))
      : 0;

    const isClaimable = launch.status === "Live";
    const buttonLabel = launch.paid ? "Mint" : "Claim Slot";
    const disabledLabel =
      launch.status === "Upcoming" ? "Not open yet" :
      launch.status === "Sold out" ? "Sold out" :
      launch.status === "Ended" ? "Ended" : buttonLabel;

    card.innerHTML =
      '<div class="sale-card-top">' +
        "<div>" +
          '<h3 id="' + launch.id + '-name">' + launch.name +
          ' <span class="sale-ticker">$' + launch.ticker + "</span></h3>" +
          '<p class="sale-line">' + launch.line + "</p>" +
        "</div>" +
        '<span class="' + statusChipClass(launch.status) + '">' + launch.status + "</span>" +
      "</div>" +
      '<dl class="sale-meta">' +
        "<div><dt>Countdown</dt>" +
        '<dd class="mono" data-countdown="' + launch.id + '">' + countdownLabel(launch, Date.now()) + "</dd></div>" +
        "<div><dt>Price</dt><dd>" + launch.priceLabel + "</dd></div>" +
      "</dl>" +
      '<div class="progress-wrap">' +
        '<p class="progress-label"><span class="mono">' +
          formatNumber(launch.claimedSlots) + " / " + formatNumber(launch.totalSlots) +
        "</span> slots claimed</p>" +
        '<div class="progress-track" role="progressbar" aria-valuemin="0" aria-valuemax="' +
          launch.totalSlots + '" aria-valuenow="' + launch.claimedSlots +
          '" aria-label="Slots claimed for ' + launch.name + '">' +
          '<div class="progress-fill" data-fill="' + launch.id + '" data-pct="' + pct + '"></div>' +
        "</div>" +
      "</div>" +
      '<p class="sale-address">Contract: <code>' + launch.contract + "</code><br>" +
      "Placeholder address shown until deployment.</p>" +
      '<button type="button" class="btn-primary" data-claim="' + launch.id + '"' +
        (isClaimable ? "" : " disabled") + ">" +
        (isClaimable ? buttonLabel : disabledLabel) +
      "</button>";

    grid.appendChild(card);
  });

  // Claim buttons: show the not-deployed notice, never a fake success.
  grid.querySelectorAll("[data-claim]").forEach((button) => {
    button.addEventListener("click", () => {
      const launch = LAUNCHES.find((item) => item.id === button.getAttribute("data-claim"));
      if (launch) showNotDeployedNotice(launch);
    });
  });

  animateProgressBars();
}

function animateProgressBars() {
  grid.querySelectorAll("[data-fill]").forEach((fill) => {
    const pct = fill.getAttribute("data-pct") + "%";
    if (reduceMotion) {
      fill.style.width = pct;
    } else {
      // Start at 0, then animate to the target width on the next frame.
      requestAnimationFrame(() => {
        requestAnimationFrame(() => { fill.style.width = pct; });
      });
    }
  });
}

/* --------------------------------------------------------------------------
   Live countdowns (preview deadlines; real deadlines come from
   readSaleState() after deployment)
   -------------------------------------------------------------------------- */
function tickCountdowns() {
  const now = Date.now();
  LAUNCHES.forEach((launch) => {
    const el = grid.querySelector('[data-countdown="' + launch.id + '"]');
    if (el) el.textContent = countdownLabel(launch, now);
  });
}

renderCards();
readSaleState(CONTRACTS.genesisLaunch).then((state) => {
  if (!state) return;
  const genesis = LAUNCHES.find((l) => l.id === "genesis");
  if (!genesis) return;
  genesis.claimedSlots = state.freeClaimed;
  genesis.totalSlots = state.freeSlots;
  genesis.deadline = state.saleEndsAt;
  genesis.status = state.phase === 1 ? "Live" : state.phase === 2 ? "Sold out" : "Ended";
  renderCards();
});
tickCountdowns();
window.setInterval(tickCountdowns, 1000);

/* Keep the stub referenced so the deploy-time wiring point stays obvious. */
void readSaleState;
