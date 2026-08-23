# 2. Containers

The system boundary drawn in [`01-context.md`](01-context.md) contains three
deployables. Each is a separate repository, a separate toolchain, and a separate
running process. This document describes what each one is, how it runs, and the
protocols that connect them; the internals of each are opened up in
[`03-components/`](03-components/).

The three names used here — **Web Application**, **Agent Runtime**, **Smart
Contracts** — are used unchanged for the rest of this documentation.

## Web Application

A Next.js application using the App Router, written in TypeScript, with wagmi
and RainbowKit for chain access and wallet connection. It runs as a Next.js
server, so it has both a client half rendered in the browser and a server half
that executes route handlers.

That split matters architecturally. Everything to do with the chain happens in
the browser, because it needs the user's wallet to sign. Everything to do with
the Agent Runtime and IPFS happens on the server, through three `POST` route
handlers, so neither the runtime's address nor the Pinata credential is exposed
to the client.

The interface covers ten pages — the landing page, the agent catalogue and each
agent's detail and chat views, the creation form, an airdrop page, a per-address
profile, a studio, and a swap page. Full detail is in
[`03-components/web-app.md`](03-components/web-app.md).

## Agent Runtime

**The Agent Runtime is ZerePy**, an MIT-licensed agent framework authored by the
Blorm team, adopted by IDLE-AI largely as it stands and supplied with the
platform's own agent configuration. Its package metadata still declares
`name = "ZerePy"`, and its FastAPI server class is still `ZerePyServer`. The
evidence for that attribution, and the boundary between what is upstream's
design and what is IDLE's, is set out in
[`03-components/agent-runtime.md`](03-components/agent-runtime.md) and recorded
as [ADR 0001](adr/0001-adopt-zerepy-runtime.md).

It is a Python project managed with Poetry, pinned to Python `>=3.10,<3.11`. The
HTTP surface is optional: an extra named `server` pulls in `fastapi` and
`uvicorn`, so the same codebase runs either as a CLI or as a service. A
`Dockerfile` and a `replit.nix` sit at the repository root, so the runtime is
packaged for both a container host and a hosted development environment.

Its runtime state is a single `ServerState` object holding the currently loaded
agent and its connection manager. When the agent loop is started, `ServerState`
runs it on a background thread, so the loop and the HTTP handlers share one
process. There is one loaded agent at a time, and that state is entirely in
memory — nothing about it is persisted, and nothing about it is on-chain.

## Smart Contracts

Solidity compiled with `0.8.28` under Hardhat with TypeScript, deployed across
four EVM testnets. Five contracts make up the set: `IdleToken` (the platform
token `IDL`), `FactoryToken` (the launchpad and registry), `ERC20Token` (the
per-agent token the factory deploys), and two exchange contracts, `Swap` and
`TokenSwap`.

The contracts are the system's database. The agent catalogue, each agent's
metadata, ownership, and supply are all contract storage, read directly by the
frontend. Full detail is in
[`03-components/smart-contracts.md`](03-components/smart-contracts.md).

## Communication

### Web Application → Agent Runtime

Two server-side route handlers are the only link between the AI half of the
system and everything else.

`POST /api/chat` accepts `{ message }` from the browser, forwards
`{ prompt: message }` to the runtime's `/chat` endpoint, and returns
`{ content: data.response }`. `POST /api/agent` accepts `{ agent }` and calls the
runtime's `/agents/{name}/load`, returning `{ content: data.status }`. Both wrap
the call in a `try`/`catch` and answer `500 { error: "Failed to generate
response" }` on any failure.

Both handlers target the same runtime host, and that host is a hardcoded
`ngrok-free.app` tunnel address written as a string literal in the two route
files rather than read from configuration. What that implies operationally is
covered in [`07-deployment.md`](07-deployment.md), and the decision to bridge
through server-side routes at all is [ADR 0009](adr/0009-api-routes-as-agent-bridge.md).

### Web Application → Smart Contracts

Direct JSON-RPC from the browser through wagmi, signed by the connected wallet.
Reads go to `FactoryToken.getAllTokens()` for the catalogue and to per-token
views for detail pages; writes are `IdleToken.approve`,
`FactoryToken.createTokenWithPayment`, and the exchange calls.

Addresses are not fixed: `src/contracts/` holds one address per contract per
network, and the component selects the set matching the connected `chainId`.
Changing chains therefore changes which deployment the interface is talking to,
with no other state carried across.

### Web Application → Pinata

`POST /api/pinata` uploads an agent icon to IPFS from the server, keeping the
Pinata credential out of the browser. The returned URL is what the creator's
transaction writes on-chain as `TokenInfo.iconURL`.

### Agent Runtime → external providers

Every external integration in the runtime is a *connection*: one module under
`src/connections/`, implementing the abstract interface in
`base_connection.py`, registered and dispatched through `connection_manager.py`.
Twenty-one such connectors ship with the runtime, covering LLM providers, social
platforms, and several chains. This is upstream ZerePy's design, and it is what
adopting the runtime bought.

### What does not communicate

There is no path from the Smart Contracts to the Agent Runtime, and none from
the Agent Runtime to the Smart Contracts. No contract calls the runtime, and the
runtime holds no contract addresses for the platform's own deployment. The two
halves of the system meet only in the Web Application, and only through the two
route handlers described above. This is the single most consequential structural
fact in the architecture; it is picked up in
[`05-data-model.md`](05-data-model.md) and
[`06-security-model.md`](06-security-model.md).

## Container diagram

```mermaid
flowchart LR
    subgraph client["User's Browser"]
        ui["<b>Web Application</b><br/>Next.js · TypeScript<br/>wagmi · RainbowKit"]
    end

    subgraph server["Next.js server"]
        api["API routes<br/>/api/chat · /api/agent · /api/pinata"]
    end

    subgraph runtime["Agent Runtime host"]
        zerepy["<b>Agent Runtime</b><br/>Python · FastAPI<br/>adopted ZerePy"]
    end

    subgraph chain["EVM testnets"]
        idle["<b>IdleToken</b><br/>IDL"]
        factory["<b>FactoryToken</b><br/>launches agent tokens"]
        swap["<b>Swap</b><br/>IDL / ETH pool"]
    end

    pinata["Pinata<br/>IPFS"]
    providers["LLM and social providers"]

    ui --> api
    ui -->|"JSON-RPC"| idle
    ui -->|"JSON-RPC"| factory
    ui -->|"JSON-RPC"| swap

    api -->|"HTTPS via ngrok tunnel"| zerepy
    api --> pinata
    zerepy --> providers

    factory -->|"deploys ERC20Token"| chain
    factory -->|"IERC20"| idle
```

## Next

- [`03-components/smart-contracts.md`](03-components/smart-contracts.md)
- [`03-components/agent-runtime.md`](03-components/agent-runtime.md)
- [`03-components/web-app.md`](03-components/web-app.md)
