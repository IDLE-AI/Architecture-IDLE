# 0007. Hardhat with TypeScript as the contract toolchain

**Status:** Accepted
**Date:** 2025-04

## Context

The contracts needed compiling, testing, deployment scripting, and source
verification — the last across four chains, two of which have explorers that no
tool supports out of the box.

Foundry was the alternative, and a strong one: fast, with tests written in
Solidity so the test and the contract share a language and a mental model.

Two things pointed the other way. The verification requirement was the sharper
of them: `mantaPacificTestnet` and `opencampus` need explicit explorer API
endpoints supplied, and Hardhat's `etherscan.customChains` is a direct
configuration answer to exactly that. And the rest of the project is TypeScript
— the frontend is Next.js, the contract bindings are `.ts` files — so a
TypeScript contract toolchain meant one language across everything the team
wrote, given that the third repository was Python adopted from upstream
([ADR 0001](0001-adopt-zerepy-runtime.md)) and not something the team worked in
daily.

## Decision

Hardhat with `@nomicfoundation/hardhat-toolbox`, Solidity `0.8.28`, and
TypeScript throughout.

Tests are `.ts` files under `test/` — `IdleToken.test.ts`,
`FactoryToken.test.ts`, `Swap.test.ts`, `TokenSwap.test.ts` — using the
toolbox's ethers and Chai integration. Deployment is one script per contract
under `scripts/`. The deployer key is read as
`const PRIVATE_KEY = vars.get("PRIVATE_KEY")` from Hardhat's encrypted variable
store. Verification is configured with an `etherscan.apiKey` entry and a
`customChains` entry per network.

## Consequences

Tests share a language and a type system with the frontend. A developer moving
between `FactoryToken.test.ts` and the wagmi call in `BuySell.tsx` is writing
the same kind of code against the same contract shape, which matters more than
usual here because the ABIs are hand-copied between repositories
([ADR 0010](0010-three-repositories.md)) — the test is one of the few places the
expected shape is written down twice and can be compared.

`customChains` made verification work on chains without first-party support.
Contracts on all four networks can be verified and read on their explorers,
which is what lets a visitor confirm that a deployed factory is the source in
this repository.

`vars.get` keeps the deployer key out of both the source and any `.env` file,
in an encrypted store — a better default than the toolchain had to offer.

Tests exercise the ABI rather than the contract's internals. Written in
TypeScript through ethers, they see what an external caller sees, so internal
state can only be asserted through public getters and there is no Solidity-level
fuzzing or invariant testing available. Coverage is also incomplete: four of the
five contracts have suites, and `ERC20Token` has none —
[`../08-future-work.md`](../08-future-work.md) item 10.

The configuration file accumulated credentials. Adding a network means adding an
`apiKey` entry, and each was written inline, so `hardhat.config.ts` now carries
real explorer keys for two networks alongside a literal and a placeholder for
the other two — [`../08-future-work.md`](../08-future-work.md) item 6. The
deployer key was handled well by `vars.get`; the verification keys were not
given the same treatment.
