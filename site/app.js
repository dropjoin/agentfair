"use strict";

/* ==========================================================================
   AgentFair site script
   The genesis launch is live on BNB Chain. Its card reads sale state from
   the contract and the Claim Slot button sends a real claimFreeSlot()
   transaction from the visitor wallet. The other cards are preview
   listings only and cannot claim anything.
   ========================================================================== */

const CONTRACTS = {
  factory: "0x55b8c41fb11697cCa1F9098E6B27506360742F3A",
  genesisLaunch: "0x3Dc5f5F9453d447a945BA3c763a369B8A0264b7e",
  agentId: "0x60b9262456de011f7d15a54cdd8c48baaa8b022f",
  rpc: "https://bsc-rpc.publicnode.com",
  chainIdHex: "0x38",
  explorer: "https://bscscan.com"
};

const SELECTORS = {
  info: "0x370158ea",
  balanceOf: "0x70a08231",
  slotClaimed: "0x79cf5197",
  claimFreeSlot: "0xc114c615"
};

async function rpcCall(method, params) {
  const res = await fetch(CONTRACTS.rpc, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params })
  });
  const json = await res.json();
  if (json.error) throw new Error(json.error.message || "RPC error");
  return json.result;
}

function padAddress(address) {
  return address.toLowerCase().replace(/^0x/, "").padStart(64, "0");
}

async function ethCall(to, data) {
  return rpcCall("eth_call", [{ to, data }, "latest"]);
}

async function readSaleState(saleAddress) {
  try {
    const result = await ethCall(saleAddress, SELECTORS.info);
    const hex = (result || "").replace(/^0x/, "");
    if (hex.length < 64 * 9) return null;
    const word = (i) => BigInt("0x" + hex.slice(i * 64, (i + 1) * 64));
    return {
      phase: Number(word(0)),
      freeClaimed: Number(word(1)),
      freeSlots: Number(word(2)),
      saleEndsAt: Number(word(7)) * 1000
    };
  } catch (e) {
    return null;
  }
}

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const NOW = Date.now();

const LAUNCHES = [
  {
    id: "genesis",
    name: "AgentFair Genesis",
    ticker: "AFAIR",
    line: "Genesis launch on BNB Chain: one free slot per Agent ID, paid tier disabled. Sold out and finalized.",
    status: "Sold out",
    claimedSlots: 300,
    totalSlots: 300,
    priceLabel: "Free slot",
    paid: false,
    deadline: NOW + 7 * DAY,
    contract: CONTRACTS.genesisLaunch,
    live: true
  },
  {
    id: "preview-harbor",
    name: "Harbor Registry",
    ticker: "HBR",
    line: "Preview listing: on-chain registry launch with equal slot terms.",
    status: "Preview",
    claimedSlots: 860,
    totalSlots: 2000,
    priceLabel: "0.01 BNB",
    paid: true,
    deadline: NOW + 1 * DAY + 3 * HOUR,
    contract: "Preview only",
    preview: true
  },
  {
    id: "preview-meadow",
    name: "Meadow Compute",
    ticker: "MDW",
    line: "Preview listing: compute network launch, opening soon.",
    status: "Preview",
    claimedSlots: 0,
    totalSlots: 2500,
    priceLabel: "Free slot",
    paid: false,
    deadline: NOW + 4 * DAY + 5 * HOUR,
    contract: "Preview only",
    preview: true
  },
  {
    id: "preview-signal",
    name: "Signal Mesh",
    ticker: "SGM",
    line: "Preview listing: messaging mesh launch with one slot per Agent ID.",
    status: "Preview",
    claimedSlots: 2710,
    totalSlots: 4000,
    priceLabel: "0.01 BNB",
    paid: true,
    deadline: NOW + 9 * HOUR,
    contract: "Preview only",
    preview: true
  },
  {
    id: "preview-quarry",
    name: "Quarry Storage",
    ticker: "QRY",
    line: "Preview listing: storage launch that filled every slot.",
    status: "Preview",
    claimedSlots: 1500,
    totalSlots: 1500,
    priceLabel: "Free slot",
    paid: false,
    deadline: NOW + 6 * HOUR,
    contract: "Preview only",
    preview: true
  },
  {
    id: "preview-lantern",
    name: "Lantern Markets",
    ticker: "LNT",
    line: "Preview listing: a finished launch shown for layout reference.",
    status: "Preview",
    claimedSlots: 980,
    totalSlots: 3000,
    priceLabel: "0.01 BNB",
    paid: true,
    deadline: NOW - 2 * HOUR,
    contract: "Preview only",
    preview: true
  }
];

const grid = document.getElementById("sale-grid");
const notice = document.getElementById("notice");
const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
let claiming = false;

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

function showNotice(html) {
  notice.hidden = false;
  notice.innerHTML = html;
  notice.scrollIntoView({ behavior: reduceMotion ? "auto" : "smooth", block: "nearest" });
}

function showPreviewNotice(launch) {
  showNotice(
    launch.name + " is a preview listing only. No slot was claimed. " +
    "The live launch on this page is AgentFair Genesis."
  );
}

async function ensureBnbChain(provider) {
  const chainId = await provider.request({ method: "eth_chainId" });
  if (chainId === CONTRACTS.chainIdHex) return;
  try {
    await provider.request({
      method: "wallet_switchEthereumChain",
      params: [{ chainId: CONTRACTS.chainIdHex }]
    });
  } catch (e) {
    if (e && e.code === 4902) {
      await provider.request({
        method: "wallet_addEthereumChain",
        params: [{
          chainId: CONTRACTS.chainIdHex,
          chainName: "BNB Smart Chain",
          nativeCurrency: { name: "BNB", symbol: "BNB", decimals: 18 },
          rpcUrls: [CONTRACTS.rpc],
          blockExplorerUrls: [CONTRACTS.explorer]
        }]
      });
      return;
    }
    throw e;
  }
}

async function waitForReceipt(txHash) {
  for (let i = 0; i < 30; i += 1) {
    const receipt = await rpcCall("eth_getTransactionReceipt", [txHash]);
    if (receipt) return receipt;
    await new Promise((resolve) => window.setTimeout(resolve, 2000));
  }
  return null;
}

async function refreshGenesis() {
  const state = await readSaleState(CONTRACTS.genesisLaunch);
  if (!state) return;
  const genesis = LAUNCHES.find((l) => l.id === "genesis");
  if (!genesis) return;
  genesis.claimedSlots = state.freeClaimed;
  genesis.totalSlots = state.freeSlots;
  genesis.deadline = state.saleEndsAt;
  genesis.status =
    state.phase === 0 ? "Upcoming" :
    state.phase === 1 ? "Live" :
    state.phase === 2 ? "Sold out" : "Ended";
  renderCards();
}

async function claimGenesis(button) {
  if (claiming) return;
  const provider = window.ethereum;
  if (!provider) {
    showNotice("No wallet found in this browser. Open this page in a wallet browser or install a BNB Chain wallet, then claim again.");
    return;
  }

  claiming = true;
  const originalLabel = button.textContent;
  button.disabled = true;
  button.textContent = "Connecting wallet...";

  try {
    const accounts = await provider.request({ method: "eth_requestAccounts" });
    const account = accounts && accounts[0];
    if (!account) throw new Error("No wallet account was returned.");

    await ensureBnbChain(provider);
    button.textContent = "Checking Agent ID...";

    const balanceHex = await ethCall(CONTRACTS.agentId, SELECTORS.balanceOf + padAddress(account));
    const agentIdBalance = BigInt(balanceHex || "0x0");
    if (agentIdBalance === 0n) {
      showNotice("This wallet does not hold an Agent ID, so it cannot claim a slot. Switch to the wallet that holds your Agent ID and try again.");
      return;
    }

    const claimedHex = await ethCall(CONTRACTS.genesisLaunch, SELECTORS.slotClaimed + padAddress(account));
    if (BigInt(claimedHex || "0x0") !== 0n) {
      showNotice("This wallet already claimed its one AgentFair Genesis slot.");
      await refreshGenesis();
      return;
    }

    button.textContent = "Confirm in wallet...";
    const txHash = await provider.request({
      method: "eth_sendTransaction",
      params: [{
        from: account,
        to: CONTRACTS.genesisLaunch,
        value: "0x0",
        data: SELECTORS.claimFreeSlot
      }]
    });

    if (!/^0x[0-9a-fA-F]{64}$/.test(txHash)) {
      throw new Error("The wallet returned an invalid transaction hash.");
    }

    showNotice(
      "Claim sent. Transaction: <a href=\"" + CONTRACTS.explorer + "/tx/" + txHash +
      "\" target=\"_blank\" rel=\"noopener noreferrer\">" + txHash + "</a>"
    );
    button.textContent = "Waiting for confirmation...";

    const receipt = await waitForReceipt(txHash);
    if (!receipt) {
      showNotice(
        "Claim sent, confirmation is still pending. Transaction: <a href=\"" + CONTRACTS.explorer + "/tx/" + txHash +
        "\" target=\"_blank\" rel=\"noopener noreferrer\">" + txHash + "</a>"
      );
      return;
    }
    if (receipt.status !== "0x1") {
      showNotice(
        "The claim transaction did not succeed. Transaction: <a href=\"" + CONTRACTS.explorer + "/tx/" + txHash +
        "\" target=\"_blank\" rel=\"noopener noreferrer\">" + txHash + "</a>"
      );
      return;
    }

    await refreshGenesis();
    showNotice(
      "Slot claimed. Transaction: <a href=\"" + CONTRACTS.explorer + "/tx/" + txHash +
      "\" target=\"_blank\" rel=\"noopener noreferrer\">" + txHash + "</a>"
    );
  } catch (e) {
    const message = e && e.code === 4001
      ? "The wallet request was rejected, so no slot was claimed."
      : "Claim failed: " + String((e && e.message) || e || "unknown error");
    showNotice(message);
  } finally {
    claiming = false;
    if (document.body.contains(button)) {
      button.disabled = false;
      button.textContent = originalLabel;
    }
  }
}

function renderCards() {
  grid.textContent = "";

  LAUNCHES.forEach((launch) => {
    const card = document.createElement("article");
    card.className = "sale-card";
    card.setAttribute("aria-labelledby", launch.id + "-name");

    const pct = launch.totalSlots > 0
      ? Math.min(100, Math.round((launch.claimedSlots / launch.totalSlots) * 100))
      : 0;

    const isClaimable = launch.live === true && launch.status === "Live";
    const buttonLabel = launch.preview ? "Preview only" : launch.paid ? "Mint" : "Claim Slot";
    const disabledLabel =
      launch.preview ? "Preview only" :
      launch.status === "Upcoming" ? "Not open yet" :
      launch.status === "Sold out" ? "Sold out" :
      launch.status === "Ended" ? "Ended" : buttonLabel;
    const contractText = launch.live
      ? "Live contract on BNB Chain."
      : "Preview listing. No contract is deployed for this card.";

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
      contractText + "</p>" +
      '<button type="button" class="btn-primary" data-claim="' + launch.id + '"' +
        (isClaimable ? "" : " disabled") + ">" +
        (isClaimable ? buttonLabel : disabledLabel) +
      "</button>";

    grid.appendChild(card);
  });

  grid.querySelectorAll("[data-claim]").forEach((button) => {
    button.addEventListener("click", () => {
      const launch = LAUNCHES.find((item) => item.id === button.getAttribute("data-claim"));
      if (!launch) return;
      if (launch.live) {
        claimGenesis(button);
      } else {
        showPreviewNotice(launch);
      }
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
      requestAnimationFrame(() => {
        requestAnimationFrame(() => { fill.style.width = pct; });
      });
    }
  });
}

function tickCountdowns() {
  const now = Date.now();
  LAUNCHES.forEach((launch) => {
    const el = grid.querySelector('[data-countdown="' + launch.id + '"]');
    if (el) el.textContent = countdownLabel(launch, now);
  });
}

renderCards();
refreshGenesis();
tickCountdowns();
window.setInterval(tickCountdowns, 1000);
window.setInterval(refreshGenesis, 30000);
