# 0004. Fixed 1,000,000,000 supply for every launched token

**Status:** Accepted
**Date:** 2025-04

## Context

A launchpad that deploys a token per agent has to decide who chooses the supply.

Letting the creator choose is the flexible answer, and it is what a general
token factory would do. It is also the answer that makes a catalogue hard to
read. When one agent has ten thousand tokens and the next has a quadrillion, a
per-token price tells a browser nothing, holdings cannot be compared at a
glance, and the numbers in the interface stop carrying meaning across rows. The
first thing a visitor does on a launchpad is compare agents; a variable supply
makes that comparison require arithmetic every time.

There is a second consideration. A creator-supplied supply is one more field on
a form that already asks for a name, a ticker, an icon, a description, two
links, a behaviour, and a payment — and it is the one field where a poor choice
is permanent and hard to explain.

## Decision

Supply is a constant, not a parameter:

```solidity
uint256 constant FIXED_TOTAL_SUPPLY = 1_000_000_000 * 10 ** 18;
```

Every `ERC20Token` the factory deploys is constructed with
`FIXED_TOTAL_SUPPLY`, minted in full to the factory at deployment. The value is
also written into each agent's `TokenInfo.totalSupply` record, so the catalogue
carries it without a separate call.

## Consequences

Every agent token is directly comparable. A holding of ten million means the
same fraction of every agent on the platform, so quantities and prices can be
read across the catalogue without conversion. This is the property the decision
was made for, and it is the reason the interface can show a row of agents side
by side and have the numbers mean something.

Supply cannot be inflated after launch. `ERC20Token` has no `mint` function of
its own — the entire supply is minted in the constructor and nothing can add to
it afterwards, not the factory, not the creator, not the platform. An agent's
supply is fixed from the moment the contract exists, and a holder can verify
that from the bytecode without trusting anyone.

The creation form is one field shorter, and the field removed is the one whose
consequences are least obvious to someone launching their first token.

The cost is that the circulating fraction is not fixed at all. Since
`amountOfTokens` is `_paymentAmount * 100_000` against a constant supply, what
varies between agents is not how many tokens exist but how many are in
circulation. An agent launched with a small payment has almost its entire supply
sitting in the factory; one launched with a large payment has a substantial
float. Two agents with identical `totalSupply` in the catalogue can therefore
have very different amounts actually held — a distinction the interface's supply
figure does not itself convey. The economics of that are set out in
[ADR 0003](0003-pay-in-platform-token.md), and what the factory does with the
remainder is described in
[`../03-components/smart-contracts.md`](../03-components/smart-contracts.md).
