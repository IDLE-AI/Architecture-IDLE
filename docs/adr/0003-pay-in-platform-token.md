# 0003. Charge for agent creation in the platform token

**Status:** Accepted
**Date:** 2025-04

## Context

Creating an agent deploys a contract and writes a permanent record into the
factory's storage. If that were free, the catalogue would fill with empty
launches faster than anyone could browse it — the cost of a spam entry would be
gas alone, and on a testnet gas is free from a faucet.

So creation had to cost something. The question was what.

Charging in the chain's native currency is the obvious answer and the one that
asks least of the user. But IDLE-AI has its own token, `IdleToken`, with the
symbol `IDL` and a fixed billion supply minted at deployment. A platform token
that nothing requires is a token with no reason to be held: it can be listed and
traded, but nothing in the system creates demand for it.

The two problems have one answer between them.

## Decision

Creation is paid for in `IDL`, and the amount paid determines the creator's
allocation of their own agent's token.

`createTokenWithPayment` takes `uint256 _paymentAmount` and, before doing
anything else, checks both sides of the ERC-20 payment:

```solidity
require(
    idleToken.allowance(msg.sender, address(this)) >= _paymentAmount,
    "IDLE allowance insufficient"
);
require(
    idleToken.balanceOf(msg.sender) >= _paymentAmount,
    "Saldo IDLE tidak cukup"
);
idleToken.transferFrom(msg.sender, address(this), _paymentAmount);
```

The allocation follows from the payment:

```solidity
uint256 tokensPerIDLE = 100_000;
uint256 amountOfTokens = _paymentAmount * tokensPerIDLE;
```

## Consequences

`IDL` acquires a concrete use. Anyone who wants to launch an agent must hold it
first, which is why the interface has a `/swap` page at all: obtaining `IDL`
against native currency is a prerequisite step in the platform's own headline
flow. The platform token stops being an asset the project happens to have issued
and becomes the thing the platform runs on.

The creation price is denominated in the platform's own unit rather than in the
chain's, so it is the same number on all four networks even though the native
currencies differ. Pricing is a platform decision rather than a per-chain one.

Creation is a two-transaction flow. ERC-20 payment always requires `approve`
before `transferFrom`, so a creator signs twice: once to authorise the factory,
once to launch. `CreateForm` sequences both, and the flow is drawn out in
[`../04-flows.md`](../04-flows.md).

The payment accumulates in the factory with no way out. `_paymentAmount` is
transferred in and no function in `FactoryToken` transfers `IDL` out, so
creation revenue is collected but not yet usable —
[`../08-future-work.md`](../08-future-work.md) item 3.

The allocation formula ties the two halves of the decision together, and it has
a consequence worth stating explicitly. Because `amountOfTokens` is
`_paymentAmount * 100_000` while the total supply is fixed, paying more does not
buy a larger agent — it buys a larger share of the same agent. Two agents
launched with the same nominal supply can have very different circulating
fractions depending on what their creators paid, which is the property recorded
in [ADR 0004](0004-fixed-supply-per-token.md).
