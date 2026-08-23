# 0010. Three separate repositories rather than a monorepo

**Status:** Accepted
**Date:** 2025-04

## Context

IDLE-AI is three deployables with three unrelated toolchains. The contracts are
Solidity built with Hardhat and npm. The frontend is Next.js with its own npm
tree. The agent runtime is Python managed by Poetry, pinned to
`>=3.10,<3.11`, packaged with a `Dockerfile` and a `replit.nix`.

A monorepo would put all three under one root. The appeal is real: ABIs and
addresses could be generated once and imported everywhere, a single commit could
span a contract change and the frontend update that follows it, and there would
be one place to look.

The difficulty is that the three share nothing to hoist. A JavaScript workspace
tool manages the two npm trees but has nothing to say about Poetry, so the
Python project sits inside the repository without participating in it. And one
of the three is not the team's code at all: the runtime is adopted from
upstream ZerePy ([ADR 0001](0001-adopt-zerepy-runtime.md)), so it carries its
own history, its own licence, and — if it is ever to be reconciled with later
upstream work — its own relationship to a remote.

## Decision

One repository per deployable: `SmartContract-IDLE`, `Frontend-IDLE`, and
`AIAgent-IDLE`. Each has its own toolchain, its own dependency manifest, and its
own history.

## Consequences

Each repository stays small and its toolchain uncomplicated. A contributor
clones one thing, runs one install command, and has a working environment —
`npx hardhat compile`, or `npm run dev`, or `poetry install --extras server` —
with no root configuration to understand first and no way for one project's
tooling to interfere with another's.

The adopted runtime keeps a clean seam against upstream. `AIAgent-IDLE` is a
ZerePy tree with IDLE's agent configurations added, and nothing else, so a diff
against upstream shows exactly what diverged. That seam is what makes tracking
ZerePy later a tractable job rather than an untangling — and it is worth the
most of anything this decision buys, given that item 9 in
[`../08-future-work.md`](../08-future-work.md) is about recovering the base
revision that was never recorded.

ABIs and addresses are duplicated by hand. `Frontend-IDLE/src/contracts/` holds
ABIs pasted in as TypeScript literals and addresses typed in per network, none
of it generated from Hardhat's artifacts. There is no shared source of truth and
nothing checks that a binding matches the deployed contract, so alignment is a
manual step after every deployment — which is where the uneven coverage
described in [ADR 0006](0006-four-testnet-deployment.md) comes from.

That gap is also why the frontend came to carry interfaces with no contracts
behind them. `ABI.ts` exports `BONDING_CURVE_TOKEN_ABI`,
`FACTORY_EXCHANGE_ABI`, and `AI_INTERACTION_ABI`, along with two addresses,
naming three contracts that have no source in
`SmartContract-IDLE/contracts/`. In a monorepo, an import from a generated
artifact would not have resolved and the divergence would have surfaced at build
time. Across repositories the two sides can describe different systems
indefinitely without anything noticing —
[`../08-future-work.md`](../08-future-work.md) item 5, and the full picture in
[`../07-deployment.md`](../07-deployment.md).

Changes that span deployables span repositories. A contract change, its ABI
update, and the frontend that uses it are three commits in two places with no
atomic relationship, so ordering and coordination are the developer's to manage.
