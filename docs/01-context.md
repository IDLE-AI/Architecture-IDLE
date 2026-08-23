# 1. System Context

IDLE-AI is a launchpad for AI agents that have their own tradable token. A
creator describes an agent — its name, its icon, its links, and the behaviour it
should have — and pays for the launch in the platform's own ERC-20, `IDL`. In
return, a fresh ERC-20 is deployed on-chain for that agent, the creator receives
an allocation of it, and the agent appears in a public catalogue where anyone
can trade its token or open a chat with it.

Two things are therefore true of every agent at once: it is a **conversational
system**, backed by a Python runtime that speaks to large language model
providers and social platforms, and it is an **on-chain asset**, backed by a
contract that any wallet or block explorer already understands. The rest of this
documentation is largely the story of how those two halves are built and where
they meet.

This document describes the outermost view: who uses the system, what it depends
on, and where its boundary falls. The three deployables inside that boundary are
opened up in [`02-containers.md`](02-containers.md).

## Actors

**Creator** — describes an agent and funds its launch. The creator holds `IDL`,
approves the factory contract to spend it, and calls the creation function. In
exchange the creator receives an allocation of the newly minted agent token,
sized by how much was paid, and becomes the `owner` recorded against that
agent's on-chain record.

**Trader** — buys and sells agent tokens without necessarily having launched
anything. A trader browses the catalogue, reads an agent's metadata, and
exchanges tokens through one of the platform's exchange mechanisms. Traders also
swap between `IDL` and the chain's native currency in order to obtain the
platform token in the first place.

**Agent Operator** — runs the agent runtime and configures its connections,
supplying the credentials for the LLM providers and social platforms an agent
speaks through. In the current deployment this actor is the platform itself: the
runtime is a single service the platform hosts, holding a single agent
configuration. It is named separately here because it is a genuinely distinct
role, and because the relationship between the operator and the on-chain record
is the seam described in [`05-data-model.md`](05-data-model.md).

## External systems

**LLM Providers** — supply the completions that make an agent a conversational
system. The runtime carries connectors for OpenAI, Anthropic, Groq, Together,
Ollama, XAI, EternalAI, Galadriel, Hyperbolic, Perplexity, and Allora. Which of
these is active depends entirely on the agent's configuration file; the platform
agent as shipped configures `openai`.

**Social Platforms** — where an agent can act rather than only reply. Connectors
exist for Twitter/X, Farcaster, Discord, and Echochambers.

**EVM Testnets** — where the contracts live and where transactions settle. The
system is deployed to Sepolia (chain `11155111`), EDU Chain Testnet (`656476`),
Sonic Blaze Testnet (`57054`), and Manta Pacific Testnet (`3441006`). All four
have deployed addresses recorded in the frontend; the wallet layer registers the
first three. The full picture is in [`07-deployment.md`](07-deployment.md).

**IPFS via Pinata** — stores agent icons. The web application uploads through
its own server-side route, and the resulting URL is written into the agent's
on-chain record as `iconURL`.

**Wallet** — supplies the user's account and signs every transaction. The web
application integrates wallets through RainbowKit and WalletConnect; the system
itself never holds a user key.

## Where the boundary falls

Inside the boundary are the three deployables the platform builds and operates:
the **Web Application**, the **Agent Runtime**, and the **Smart Contracts**.

Outside it are the LLM providers, the social platforms, the chains themselves,
IPFS, and the user's wallet. The system depends on all of them and controls none
of them. Two consequences follow, and both recur throughout this documentation.

The first is that the chain is the only place where the system's state is
authoritative and public. Everything the platform records about an agent —
metadata, ownership, supply, and the catalogue itself — lives in contract
storage, which is why there is no database in this architecture.

The second is that the agent runtime's dependencies are all credentialled. Every
LLM provider and every social platform is reached with a key held by the Agent
Operator, which is why the runtime host is treated as a trust zone of its own in
[`06-security-model.md`](06-security-model.md).

## Context diagram

```mermaid
flowchart TB
    creator["Creator<br/><i>launches an agent</i>"]
    trader["Trader<br/><i>buys and sells</i>"]

    subgraph boundary["IDLE-AI"]
        direction TB
        webapp["Web Application"]
        runtime["Agent Runtime<br/><i>adopted ZerePy</i>"]
        contracts["Smart Contracts"]
    end

    llm["LLM Providers<br/><i>OpenAI · Anthropic · others</i>"]
    social["Social Platforms<br/><i>X · Farcaster · Discord</i>"]
    chains["EVM Testnets<br/><i>Sepolia · EDU Chain · Sonic</i>"]
    ipfs["IPFS<br/><i>via Pinata</i>"]
    wallet["Wallet<br/><i>via WalletConnect</i>"]

    creator --> webapp
    trader --> webapp

    webapp -->|"signs transactions"| wallet
    webapp -->|"chat and load"| runtime
    webapp -->|"uploads icons"| ipfs
    webapp -->|"reads and writes"| contracts

    runtime -->|"completions"| llm
    runtime -->|"posts and reads"| social

    wallet -->|"broadcasts"| chains
    contracts -.->|"deployed on"| chains
```

The Agent Runtime derives from ZerePy, an MIT-licensed agent framework by the
Blorm team. That provenance is stated wherever the runtime is described; the
evidence and the full attribution are in
[`03-components/agent-runtime.md`](03-components/agent-runtime.md).

## Next

- [`02-containers.md`](02-containers.md) — the three deployables and the
  protocols between them.
