# 0006. Deploy across four testnets rather than committing to one

**Status:** Accepted
**Date:** 2025-04

## Context

IDLE-AI was built during a period of active ecosystem programmes, when several
EVM chains were courting new projects at once with grants, hackathons, and
visibility for anything deployed on them.

Each chain reached a different audience. Sepolia is where Ethereum developers
already are and where a demonstration needs no explanation. Sonic and Manta
Pacific were running their own campaigns. EDU Chain — OpenCampus — sits in an
education-focused ecosystem with its own community.

Committing to a single chain would have meant choosing one of those audiences
and forgoing the rest. Since the contracts are plain Solidity with no chain-
specific dependencies — no precompiles, no bridges, no oracles, no assumptions
about block time — deploying to several cost little more than deploying to one.

## Decision

Deploy the contract set to four testnets, and record an address per network in
the frontend.

`hardhat.config.ts` configures `mantaPacificTestnet` (`3441006`), `sonicTestnet`
(`57054`), `sepolia` (`11155111`), and `opencampus` (`656476`), each with its
RPC endpoint and `accounts: [PRIVATE_KEY]`, plus a `customChains` verification
entry giving that chain's explorer API and browser URLs.

`Frontend-IDLE/src/contracts/` holds one address export per contract per
network, and pages resolve which to use from the connected `chainId`.

## Consequences

The platform can be demonstrated wherever its audience is. A judge, a grant
reviewer, or a community on any of the four chains can connect a wallet they
already use and launch an agent, without the project having to pick which
ecosystem to belong to.

The contracts proved portable. The same Solidity deployed unmodified across four
EVM chains, and `customChains` made source verification work even on the chains
Hardhat has no first-party support for — which is a real result, since it
demonstrates the design carries no hidden dependency on any one chain.

Four address sets are maintained by hand. Each deployment produces addresses
that a person copies into `Frontend-IDLE/src/contracts/`, with no generated
artefact and no check that a given export matches a live deployment. The
coverage is already uneven: `Swap` has three addresses where `FactoryToken` has
four, and `TokenAddressEduChainTestnet` currently holds the same value as
`TokenAddressSonic`.

Liquidity and activity split four ways. Each chain has its own factory, its own
catalogue, and its own reserves, so an agent launched on one chain does not
exist on another and the tokens on each are traded against separate pools.

Deployment has drifted from what the wallet registers. `getDefaultConfig`
registers three chains — Sepolia, EDU Chain, and Sonic — while Manta Pacific has
deployed addresses for `IdleToken` and `FactoryToken` and no way to reach them
through the interface. Nothing enforces agreement between the two lists, so the
drift is silent. Both sides are set out in
[`../07-deployment.md`](../07-deployment.md).
