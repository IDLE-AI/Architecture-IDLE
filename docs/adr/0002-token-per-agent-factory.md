# 0002. One ERC-20 per agent, deployed by an on-chain factory

**Status:** Accepted
**Date:** 2025-04

## Context

An agent needs an asset if people are going to own a piece of it. The question
was what form that asset should take.

Three options were realistic. A single shared platform token with internal
accounting — one contract tracking per-agent balances in a mapping — is the
cheapest to launch, because creating an agent costs a storage write rather than
a deployment. Off-chain balances in a database are cheaper still, and give the
platform complete control over the ledger. Or each agent gets its own real
ERC-20, deployed at launch.

The trade-off is between cost and legibility. Internal accounting means an
agent's "token" only exists inside the platform's contract: no wallet displays
it, no explorer indexes it, no external venue can list it. Off-chain balances
mean it does not exist on-chain at all, and the platform is the sole authority
for who owns what. Both are cheaper; neither produces something a holder can
take elsewhere.

## Decision

Every agent gets its own ERC-20, deployed on-chain at the moment of launch by a
factory contract.

`FactoryToken.createTokenWithPayment` deploys
`new ERC20Token(_name, _ticker, FIXED_TOTAL_SUPPLY, address(this))` and records
a `TokenInfo` describing the agent, pushing it onto the `tokens` array and
writing it into the `tokenDetails` mapping. `ERC20Token` is a minimal
OpenZeppelin `ERC20` with an `Ownable` owner and nothing else — seventeen lines,
with no functions of its own.

## Consequences

Each agent's token is a real ERC-20 that every wallet, explorer, and exchange
already understands. A holder can add it by address, see it in their balance,
transfer it to anyone, and — in principle — trade it anywhere, without the
platform's participation. That is the property the two cheaper options could not
provide, and it is what makes "owning a piece of an agent" mean something
concrete.

The factory doubles as a registry. `getAllTokens()` returns every agent ever
launched in a single call, which is what lets the catalogue render with no
indexer, no subgraph, and no database anywhere in the architecture — see
[`../05-data-model.md`](../05-data-model.md).

Each launch costs a contract deployment's gas rather than a storage write. On
the testnets the platform runs on this is immaterial; on a mainnet it would be
the dominant cost of creating an agent, and it scales with nothing — a launch
costs the same whether the agent attracts one holder or ten thousand.

The factory holds every token's full supply. `ERC20Token` mints to its `_owner`,
and the factory passes `address(this)`, so the entire 1,000,000,000 supply
begins in the factory's balance and only the two allocations leave it. That
concentration is what makes `FactoryToken.swapToken` able to price trades at all
— the factory's own balances are the reserves — and it means the factory is
simultaneously the registry, the issuer, and the venue. The value custody that
follows is described in
[`../06-security-model.md`](../06-security-model.md).
