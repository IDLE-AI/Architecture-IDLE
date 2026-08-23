# 6. Security Model

## How to read this

This document maps the system's trust boundaries: which zones exist, what each
one holds, who is authorised to do what within it, and where value and
credentials sit. It is a description of the system's current properties, not an
assessment of them.

Where a property has a natural next step, that step is described in
[`08-future-work.md`](08-future-work.md) and referenced by item number. Remedies
belong there; this document confines itself to what is.

## Trust zones

**The chain.** Public, permissionless, and tamper-evident. Every `require`
holds unconditionally, every balance is verifiable by anyone, and no
participant — including the platform — can alter a settled transaction. What is
written here is durable and legible to everyone. This is the strongest zone in
the system, and it is where the platform's system of record lives.

**The Next.js server.** Runs the three API route handlers. It holds the Pinata
JWT (`PINATA_JWT`, server-side only) and the address of the Agent Runtime. It
signs nothing and holds no chain key. Its purpose in this model is to be the
only party that knows how to reach the runtime and how to authenticate to
Pinata, so neither fact reaches the browser.

**The Agent Runtime host.** Holds every credential the agent needs to act: LLM
provider keys, social platform tokens, and any chain keys configured for the
runtime's own connectors. It runs the agent loop on a background thread and
serves the HTTP surface. It is the most credential-dense zone in the system, and
it is operated by the Agent Operator rather than by any user.

**The browser.** Entirely under the user's control. Everything rendered here is
public data — contract reads and IPFS content. The user's private key stays in
their wallet and never enters the application.

**External providers.** LLM providers, social platforms, Pinata, and RPC
endpoints. Outside the system's control, reached with credentials the platform
holds, and trusted to return what they are asked for.

## Trust boundary diagram

```mermaid
flowchart TB
    subgraph browser["Browser — user-controlled"]
        ui["Web Application client"]
        wallet["Wallet<br/><i>holds the user's key</i>"]
    end

    subgraph nextjs["Next.js server — platform-controlled"]
        routes["/api/chat · /api/agent · /api/pinata"]
        jwt["Pinata JWT<br/>runtime hostname"]
    end

    subgraph host["Agent Runtime host — operator-controlled"]
        server["ZerePyServer + agent loop"]
        creds["LLM keys · social tokens<br/>connector chain keys"]
    end

    subgraph chainzone["EVM testnets — public"]
        contracts["IdleToken · FactoryToken<br/>ERC20Token · Swap · TokenSwap"]
    end

    providers["LLM and social providers"]
    pinata["Pinata / IPFS"]

    ui -->|"same origin"| routes
    ui -->|"signing request"| wallet
    wallet ==>|"signed transaction"| contracts

    routes -.->|"hardcoded ngrok tunnel<br/>no authentication"| server
    routes -->|"JWT held server-side"| pinata
    server -->|"credentialled"| providers

    ui -->|"public reads"| contracts
```

The dotted edge is the boundary that carries the least protection in the
system: the Next.js server reaches the runtime over a public tunnel hostname
written as a literal in the route files, and the runtime's HTTP surface carries
no authentication of its own. Anyone who knows the hostname reaches the same ten
endpoints the platform uses, including `/agents/{name}/load`, `/agent/start`,
`/agent/stop`, and `/connections/{name}/configure`.

## Access control inventory

| Contract | Function | Who may call it |
|---|---|---|
| `IdleToken` | `mint`, `burn`, `claimToken`, `addToWhitelist`, `removeFromWhitelist`, `setTokenURI` | `onlyOwner` |
| `IdleToken` | `tokenURI`, standard `ERC20` transfers and approvals | anyone |
| `FactoryToken` | `createTokenWithPayment` | anyone holding sufficient `IDL` with an allowance set |
| `FactoryToken` | `getAllTokens`, `getTokenByAddress`, `getTokenByIndex`, `calculateSwap`, `swapToken` | anyone |
| `FactoryToken` | — | *no owner-restricted function exists; `Ownable(msg.sender)` sets an owner that nothing consults* |
| `ERC20Token` | standard `ERC20` | anyone; `Ownable` owner is the factory |
| `Swap` | `addLiquidity`, `removeLiquidity`, `calculateSwap`, `swap` | anyone — the contract has no owner and no modifiers |
| `TokenSwap` | `addPair` | **anyone** — `public`, no modifier |
| `TokenSwap` | `addLiquidity` | `onlyOwner` |
| `TokenSwap` | `swap` | anyone |

Three rows describe properties that a reader would not assume from the contract
names alone.

`FactoryToken` inherits `Ownable(msg.sender)` and therefore has an owner, but no
function in it is gated on that owner. Ownership of the factory confers no
capability.

`TokenSwap` gates the funding of a pair but not the creation of one:
`addLiquidity` is `onlyOwner`, while `addPair` carries no modifier and requires
only that the pair does not already exist. The rate a pair trades at is fixed by
whoever writes it first — [`08-future-work.md`](08-future-work.md) item 7.

`Swap` has no owner at all. Every one of its four functions is callable by
anyone, by design of the contract as written.

## Credential custody

| Credential | Where it lives | Reachable from the browser |
|---|---|---|
| User's chain key | The user's wallet | No — never enters the application |
| Pinata JWT | Next.js server environment (`PINATA_JWT`) | No |
| LLM provider keys | Agent Runtime host | No |
| Social platform tokens | Agent Runtime host | No |
| Explorer API keys | Committed in `hardhat.config.ts` | Not applicable — contract repository |
| Alchemy prices key | Committed in `CardSwap.tsx`, embedded in the request path | Yes — it is client-side code |
| WalletConnect `projectId` | Committed in `RainbowkitConfig.tsx` | Yes — it is client-side code |
| Deployer key | Committed in `deploy.txt` | Not applicable — contract repository |

The `etherscan.apiKey` block in `hardhat.config.ts` carries real verification
keys for the Sonic and Sepolia entries, a literal `"any"` for Manta Pacific, and
a placeholder string for OpenCampus. All four are in the repository and in its
history — [`08-future-work.md`](08-future-work.md) item 6.

### The deployer credential in `deploy.txt`

`SmartContract-IDLE/deploy.txt` is a plain-text file at the repository root
containing a single `forge create` command. That command carries three
credentials inline: a deployer private key, an Alchemy RPC key, and an Etherscan
API key. It entered the repository in commit `559ce36` and is present in the
working tree and in git history.

**This documentation does not reproduce the file's contents, and
`tools/verify-docs.sh` check 6 fails the build if the key appears anywhere in
it.**

Three properties follow from the file's existence:

The key is public. Anyone who has cloned, forked, or mirrored the repository at
any point since `559ce36` holds it, and rewriting history now would not reach
those copies. The credential must be treated as compromised, and any address
derived from it as under anyone's control.

The corresponding address has transaction history on Base mainnet, so the key
was used beyond testnet deployment.

The command itself targets `src/Scm2.sol:SupplyChainManagement` — a contract
that does not exist anywhere in `SmartContract-IDLE`. The file appears to be a
note carried over from unrelated work rather than a step in this project's
deployment. See [`07-deployment.md`](07-deployment.md).

### The fixed allocation recipient

`FactoryToken.createTokenWithPayment` sends a developer allocation to
`0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA`, written as a literal in the
function body. That address is the one derived from the key in `deploy.txt`.

Because the address is compiled into the contract, it cannot be changed on a
deployed factory: no setter exists, and the factory's `Ownable` owner has no
capability over it. Every launch on every network sends an allocation there for
as long as the current factories are the ones in use. Rotating the key does not
alter this; only deploying new factories does. That sequence is
[`08-future-work.md`](08-future-work.md) items 1 and 2.

## Value custody

**`IDL` collected at launch.** `createTokenWithPayment` transfers
`_paymentAmount` into the factory, and no function in `FactoryToken` transfers
`IDL` out. The accumulated balance stays with the contract permanently —
[`08-future-work.md`](08-future-work.md) item 3.

**Launched token supply.** Each `ERC20Token` mints its whole supply to the
factory. After the two allocations, the remainder stays there and serves as the
reserve that `swapToken` prices against. The factory therefore holds most of
every launched token, and that holding is what makes trading possible.

**Pool liquidity in `Swap`.** Deposits are recorded as `tokenBalances[token]`
and `ethBalance` — totals per asset, with no record of who deposited.
`removeLiquidity` requires only that the pool holds the requested amount, so any
caller may withdraw up to the pool's balance regardless of what they put in. The
`provider` field on `LiquidityAdded` and `LiquidityRemoved` records the caller
in the event log, which is not read by the contract —
[`08-future-work.md`](08-future-work.md) item 8.

**Trade execution.** Neither `Swap.swap` nor `FactoryToken.swapToken` accepts a
minimum acceptable output. Both compute the output from reserves at execution
time, so the amount received is determined by the pool state when the
transaction is included, which may differ from the state that produced the
quote.

## The boundary between the AI layer and the token layer

The two halves of the system share no trust relationship at all.

No contract calls the runtime, holds its address, or verifies anything about it.
The runtime holds no addresses for the platform's contracts and never reads the
chain. The only connection is the two Next.js route handlers described above.

The consequences are symmetric. On-chain state cannot be affected by anything
the runtime does or does not do — an agent's token behaves identically whether
its runtime is running, stopped, or absent. And the runtime's answers carry no
on-chain guarantee: nothing verifies that the agent responding on `/chat`
corresponds to the `Behavior` recorded in the `TokenInfo` a user is looking at,
because as described in [`05-data-model.md`](05-data-model.md) nothing carries
that field into the runtime at all.

## Next

- [`07-deployment.md`](07-deployment.md) — where each of these runs.
- [`08-future-work.md`](08-future-work.md) — the next step for each property here.
