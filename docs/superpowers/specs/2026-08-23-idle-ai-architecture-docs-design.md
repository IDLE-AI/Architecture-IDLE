# Design: IDLE-AI Architecture Documentation

**Date:** 2026-08-23
**Status:** Draft for review
**Type:** Documentation deliverable

## Purpose

Produce a standalone architecture documentation repository describing the
IDLE-AI system exactly as it exists today, aimed at a public /
portfolio / investor audience.

This is a documentation project. **No source code in the three existing
repositories is modified.** Architectural decisions are recorded
retrospectively, and identified weaknesses are framed as forward-looking
evolution opportunities.

The deliverable mirrors the structure agreed for
`wearelazydev-architecture`: C4-lite Markdown, Mermaid diagrams,
retrospective ADRs, an evolution roadmap, and a verification script.

## The System Being Documented

IDLE-AI is a launchpad for AI agents with an associated token per agent.
A creator describes an agent and pays in the platform's `IDL` token; the
platform deploys an ERC-20 for that agent, allocates an initial amount to
the creator, and lists it for trading. The agent itself runs on an
adopted open-source runtime and is reachable from the interface as a chat.

| Repository | Stack | Role |
|---|---|---|
| `AIAgent-IDLE` | Python 3.10, Poetry, FastAPI | Agent runtime (adopted ZerePy) |
| `SmartContract-IDLE` | Solidity 0.8.28, Hardhat, TypeScript | Token, factory, and exchange contracts |
| `Frontend-IDLE` | Next.js, TypeScript, wagmi/RainbowKit | Launchpad interface |

### Attribution: the agent runtime is ZerePy

`AIAgent-IDLE` is a derivative of **ZerePy** (MIT licensed, authored by
the Blorm team). The evidence is direct and must be stated plainly in the
documentation:

- `pyproject.toml` declares `name = "ZerePy"` with the Blorm authors.
- The README states the project is built from a modularised version of
  the Zerebro backend.
- `src/server/app.py` defines a class named `ZerePyServer`.
- `agents/idle.json` retains ZerePy's example biography text
  ("the example agent created to showcase the capabilities of ZerePy").

The modular connection system — roughly twenty connectors spanning LLM
providers, social platforms, and chains — is upstream design, not IDLE's.

**How the documentation handles this:** `03-components/agent-runtime.md`
opens with explicit attribution, describes the runtime at the level
needed to understand the system, and then focuses on what is genuinely
IDLE's: the agent configuration, which connectors matter here, and how
the runtime is joined to the token layer. The remaining component
documents cover IDLE's own work in full depth.

This is recorded as ADR 0001 — adopting a runtime rather than building
one is a real architectural decision with real consequences, and
presenting it honestly is stronger than obscuring it.

### Contracts

- **`IdleToken`** — the platform token, `Idle` / `IDL`, fixed initial
  mint of 1,000,000,000 to the deployer, with owner-only `mint`, `burn`,
  a `whitelist` mapping gating `claimToken`, and a settable `tokenURI`.
- **`ERC20Token`** — the per-agent token template; name, symbol, supply,
  and owner supplied at construction.
- **`FactoryToken`** — deploys an `ERC20Token` per agent with a fixed
  supply of 1,000,000,000, takes payment in `IDL`, stores rich agent
  metadata on-chain (`name`, `ticker`, `iconURL`, `description`,
  `Twitter`, `Website`, `Behavior`, `createdAt`, `owner`), and also
  provides a constant-product `swapToken` over its own balances.
- **`Swap`** — a constant-product pool between `IDL` and ETH, with
  `address(0)` as the ETH sentinel.
- **`TokenSwap`** — a fixed-rate pair registry: `addPair` sets a rate,
  and `swap` prices at `amountIn * rate / 1e18`.

### Agent runtime

Poetry project targeting Python 3.10, exposing a FastAPI server
(`src/server/app.py`) with endpoints for listing and loading agents,
chatting, running actions, starting and stopping the agent loop, and
configuring connections. Agent personalities are JSON files under
`agents/`.

### Frontend

Next.js App Router with wagmi, RainbowKit, and Xellar Kit for wallet
connection; Pinata for IPFS uploads; Chart.js, Recharts, and
lightweight-charts for price display. Two server-side API routes,
`/api/chat` and `/api/agent`, bridge the browser to the agent runtime.

## Findings to Document

The repository owner has directed that all findings be published as-is,
in the neutral, forward-looking tone used throughout. They are recorded
in `06-security-model.md` as statements of the system's current
properties and in `08-future-work.md` as directions of travel.

**One boundary applies:** the documentation describes the exposure of the
deployer credential but does not reproduce the credential itself.
Reprinting it would duplicate a secret rather than describe an
architecture, and adds nothing a reader needs. The corresponding address
is included, because it is written permanently into deployed contract
bytecode and is already public on-chain.

Findings:

1. **Deployer credential in the repository.** `deploy.txt` at the root of
   `SmartContract-IDLE` contains a deployment command including a raw
   private key, committed in `559ce36`. The corresponding address,
   `0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA`, has transaction history
   on Base mainnet, so it is not testnet-only. The credential must be
   considered permanently compromised.
2. **That address is hardcoded in `FactoryToken`.** Every call to
   `createTokenWithPayment` transfers a developer allocation to it,
   equal to the amount allocated to the creator. Because the address is
   baked into deployed bytecode, changing it requires redeployment.
3. **No withdrawal path in `FactoryToken`.** `IDL` collected as payment
   accumulates in the contract; no function returns it.
4. **The agent bridge is an ngrok tunnel.** `/api/chat` and `/api/agent`
   target a hardcoded `ngrok-free.app` URL. Free ngrok hostnames are
   ephemeral, so the link between the interface and the agent runtime is
   not durable.
5. **Frontend references contracts absent from the contract repository.**
   `src/contracts/ABI.ts` exports `BONDING_CURVE_TOKEN_ABI`,
   `FACTORY_EXCHANGE_ABI`, and `AI_INTERACTION_ADDRESS`; no
   `BondingCurveToken`, `FactoryExchange`, or `AIInteraction` source
   exists in `contracts/`.
6. **Provider and explorer API keys are committed.** `hardhat.config.ts`
   hardcodes block-explorer keys; an Alchemy key appears in
   `deploy.txt` and again in `src/components/CardSwap.tsx`.
7. **`TokenSwap.addPair` is unrestricted.** Any caller may create a pair
   at any rate, and `swap` prices from that rate with no curve.
8. **`Swap` tracks liquidity per token, not per provider**, and neither
   `Swap` nor `FactoryToken.swapToken` accepts a minimum output.

## Deliverable Structure

```
Architecture-IDLE/
├── README.md
├── docs/
│   ├── 01-context.md
│   ├── 02-containers.md
│   ├── 03-components/
│   │   ├── smart-contracts.md
│   │   ├── agent-runtime.md
│   │   └── web-app.md
│   ├── 04-flows.md
│   ├── 05-data-model.md
│   ├── 06-security-model.md
│   ├── 07-deployment.md
│   ├── 08-future-work.md
│   └── adr/
│       ├── README.md
│       └── 0001..0010-*.md
└── tools/
    ├── verify-docs.sh
    └── known-addresses.txt
```

Conventions are identical to the `wearelazydev-architecture` deliverable:
English, Mermaid-only diagrams, verbatim identifiers, a self-contained
README, no placeholders, and no contract address that does not appear in
the source repositories.

`07-deployment.md` is larger here than in the previous deliverable
because IDLE-AI targets four networks — Sepolia, Manta Pacific Testnet,
Sonic Testnet, and EDU Chain (opencampus) — each with its own deployed
addresses recorded in `Frontend-IDLE/src/contracts/`.

## Architecture Decision Records

| # | Decision |
|---|---|
| 0001 | Adopt ZerePy as the agent runtime rather than building one |
| 0002 | One ERC-20 token per agent, deployed by an on-chain factory |
| 0003 | Charge for agent creation in the platform token `IDL` |
| 0004 | Fixed 1,000,000,000 supply for every launched token |
| 0005 | Store agent metadata on-chain in the factory |
| 0006 | Deploy across four testnets rather than committing to one |
| 0007 | Hardhat with TypeScript as the contract toolchain |
| 0008 | Next.js App Router with RainbowKit and Xellar Kit |
| 0009 | Server-side API routes as the bridge to the agent runtime |
| 0010 | Three separate repositories rather than a monorepo |

## Constraints

- No modification to `AIAgent-IDLE`, `SmartContract-IDLE`, or
  `Frontend-IDLE`.
- The documentation repository is prepared locally and reviewed before
  any push.
- Tone is descriptive and forward-looking throughout.
- The deployer credential is described, never reproduced.

## Success Criteria

- A reader who opens only `README.md` understands what the platform
  does, who uses it, and how an agent goes from a form to a tradable
  token.
- Every statement traces to a specific contract function, endpoint,
  route, or configuration file.
- The ZerePy provenance is unmistakable to any reader.
- Every diagram renders on github.com.
- No placeholders and no invented addresses.

## Out of Scope

- Changing any application source code.
- Remediating the findings above.
- Documenting ZerePy's internal architecture beyond what is needed.
- A documentation website or CI pipeline.
- Pushing to GitHub, which happens only after review.
