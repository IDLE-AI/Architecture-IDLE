# 0005. Store agent metadata on-chain in the factory

**Status:** Accepted
**Date:** 2025-04

## Context

The interface needs each agent's name, ticker, icon, description, links, and
behaviour in order to render a catalogue and a detail page. Those values had to
live somewhere the frontend could reach for every agent, cheaply and without
authentication.

Three placements were available.

A database behind an API is the conventional answer and the most flexible: rich
queries, cheap writes, and metadata that can be corrected. It also adds a fourth
deployable to a system that has three, along with a host, a schema, a
deployment, and a source of truth that can disagree with the chain.

A URI per token — the NFT convention — stores one string on-chain and puts the
rest in a JSON document on IPFS. Storage cost is minimal and the metadata is
arbitrary. But rendering a catalogue then means one HTTP fetch per agent, and
every fetch depends on a gateway being reachable.

Or the metadata goes into the contract, alongside the record the factory already
has to write.

## Decision

`TokenInfo` carries the agent's full description on-chain:

```solidity
struct TokenInfo {
    string name;
    string ticker;
    string iconURL;
    string description;
    string Twitter;
    string Website;
    string Behavior;
    uint256 createdAt;
    address owner;
    uint256 totalSupply;
    address tokenAddress;
}
```

Only the icon is externalised: `iconURL` is a gateway URL produced by uploading
the image through `POST /api/pinata`. Everything else — including the prose
`description` and the `Behavior` text describing how the agent should act — is
stored as a string in contract storage.

Each record is written twice, pushed onto `tokens` and assigned into
`tokenDetails[tokenAddr]`, so the catalogue and the single-agent lookup each
have a direct read.

## Consequences

The entire catalogue is one call. `getAllTokens()` returns every agent with all
its metadata, and the interface renders from that single response with no
per-agent fetch, no gateway dependency, and no pagination. **This is why the
platform has three deployables rather than four** — there is no backend to
build, host, secure, or keep in sync, because the contract is the backend. The
flow is drawn in [`../04-flows.md`](../04-flows.md).

The metadata inherits the chain's properties. It is public, permanent, and
verifiable by anyone; an agent's description cannot be quietly altered, and the
record survives independently of whether the platform's frontend is running at
all.

Storage gas scales with the text supplied. A creator who writes a long
description and a long behaviour pays for every byte of both at launch, which
makes the creation cost variable in a way the fixed `_paymentAmount` does not
reflect.

Metadata cannot be corrected. There is no setter for any field of `TokenInfo` —
a typo in a ticker, a link that stops resolving, or a changed website is
permanent for that agent on that chain. This is the direct trade against the database option, and
it is the cost the decision accepts most consciously.

Each record is stored twice, so both writes are paid at launch. The array serves
`getAllTokens()` and `getTokenByIndex()`; the mapping serves
`getTokenByAddress()`. Duplication buys the direct read on both access paths and
guarantees the two views cannot diverge, since both are written from the same
struct in the same transaction.

One field stores intent that nothing acts on. `Behavior` describes how the agent
should behave, but the runtime reads its personality from JSON files on its own
host and never reads the chain — so the value is recorded and displayed without
configuring anything. That gap is the seam described in
[`../05-data-model.md`](../05-data-model.md), and closing it is what would make
each on-chain record correspond to a distinct running agent.
