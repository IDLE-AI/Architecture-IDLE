# 8. Future Work

IDLE-AI is a working platform. Agents can be launched, their tokens exist on
four chains, the catalogue renders from contract state, and the conversational
runtime answers. What follows is the next stage of that work, ordered by
leverage: the items nearer the top unlock more of what comes after them.

The numbering here is fixed. Earlier documents reference these items by number,
so items keep their positions.

---

## 1. Rotate the deployer credential

**Today.** `SmartContract-IDLE/deploy.txt` contains a `forge create` command with
a deployer private key inline, committed in `559ce36` and present in the
repository's history. The address derived from that key has transaction history
on Base mainnet. Because the repository has been public, the credential should
be assumed to be held by others; removing the file now would not reach copies
already taken.

**The change.** Generate a new deployer key, held in Hardhat's encrypted
variable store as the configuration already expects. Move any remaining balance
from the old address. Transfer the `Ownable` ownership of the deployed
`IdleToken` and `TokenSwap` instances on each network to the new address, since
those are the contracts whose owner-gated functions carry real capability.
Purge the file from history, understanding that this closes the door going
forward rather than retroactively.

**What it unlocks.** Every contract capability that is currently owner-gated —
`mint`, `claimToken`, whitelist management — becomes attributable to a
credential the team controls exclusively. Nothing that holds value can be
operated with confidence until this is done, which is why it is first.

**Note what this does not do.** Rotating the key does not change the address
written into the deployed factories. That is item 2, and item 2 is the one that
actually closes the loop.

---

## 2. Redeploy the factory with a configurable allocation recipient

**Today.** `FactoryToken.createTokenWithPayment` sends a developer allocation to
`0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA` — a literal in the function body,
and the address derived from the credential in item 1. It is compiled into the
bytecode of all four deployed factories, and no setter or owner capability can
change it. Every launch continues to send an allocation there.

**The change.** Replace the literal with a state variable set at construction
and updatable by the owner:

```solidity
address public devRecipient;

constructor(address _idleTokenAddress, address _devRecipient) {
    idleToken = IERC20(_idleTokenAddress);
    devRecipient = _devRecipient;
}

function setDevRecipient(address _devRecipient) external onlyOwner {
    devRecipient = _devRecipient;
}
```

Then redeploy the factory on each of the four networks and update the four
exports in `Frontend-IDLE/src/contracts/FactoryToken.ts`. Agents launched
through the previous factories keep their tokens — those are independent
`ERC20Token` contracts — but their catalogue entries live in the old factory's
storage, so a migration pass that replays `getAllTokens()` into the new registry
is worth planning alongside.

**What it unlocks.** This is the item that makes the platform able to hold
value. Together with item 1 it means every allocation goes somewhere the team
controls, and the recipient becomes an operational setting rather than a
property of the bytecode.

---

## 3. Give the factory a withdrawal path

**Today.** `createTokenWithPayment` transfers `_paymentAmount` in `IDL` into the
factory on every launch. No function in `FactoryToken` transfers `IDL` out. The
balance accumulates and stays there.

**The change.** Add an owner-gated withdrawal:

```solidity
function withdrawIdle(address to, uint256 amount) external onlyOwner {
    idleToken.transfer(to, amount);
}
```

Two design points are worth settling at the same time. The factory also holds
the unallocated remainder of every launched token, and that remainder is the
reserve `swapToken` prices against — so a withdrawal function scoped to `IDL`
only, rather than a general token sweep, keeps trading intact by construction.
And since this is the first function that would make `FactoryToken`'s inherited
`Ownable` meaningful, it is the moment to confirm the owner is the rotated
credential from item 1.

**What it unlocks.** Creation revenue becomes revenue. The pricing decision in
[ADR 0003](adr/0003-pay-in-platform-token.md) gains its other half: fees that
are collected and can also be used.

---

## 4. Make the runtime endpoint configuration

**Today.** `/api/chat` and `/api/agent` each contain a hardcoded
`ngrok-free.app` hostname. Free tunnels take a new hostname on every restart,
so when the tunnel cycles, both routes return their `500` response until two
source files are edited and the frontend is redeployed.

**The change.** Read the base URL from an environment variable — server-side
only, so it stays out of the browser — and give the runtime a stable home:
either a reserved domain pointed at the host, or the container the `Dockerfile`
already describes running behind a fixed address. Adding a timeout and a health
probe against the runtime's `GET /` status route lets the interface distinguish
"the agent is thinking" from "the tunnel is gone", which the current shared
error message cannot.

**What it unlocks.** The conversational half of the platform becomes something
that stays up. This is one of the two items that move IDLE-AI from a
demonstration to a service.

---

## 5. Reconcile the contract interfaces the frontend carries

**Today.** `Frontend-IDLE/src/contracts/ABI.ts` exports
`BONDING_CURVE_TOKEN_ABI`, `FACTORY_EXCHANGE_ABI`, and `AI_INTERACTION_ABI`,
along with `FACTORY_EXCHANGE_ADDRESS` and `AI_INTERACTION_ADDRESS`. The contract
repository contains five contracts, none of which is a bonding-curve token, a
factory exchange, or an AI interaction contract.

**The change.** Determine which of the three each address corresponds to, if
any, by inspecting the deployed bytecode at those addresses. Each resolves one
of three ways: the source exists elsewhere and belongs in
`SmartContract-IDLE/contracts/`; the deployment is real but the source is lost,
in which case the ABI is the specification and the contract should be
reimplemented and redeployed; or neither is live, in which case the exports come
out.

The bonding-curve interface is the most interesting of the three. The interface
already present, plus the `BondingProggress` component in the frontend, describe
a pricing model materially different from the constant-product reserves the
factory uses today — this item is as much a product decision as a cleanup.

**What it unlocks.** One statement of what the platform's contract surface
actually is. This is the second item that turns the platform into a service:
right now a reader of the frontend and a reader of the contracts see two
different systems.

---

## 6. Move committed keys into configuration

**Today.** Three credentials live in source: explorer API keys in the
`etherscan.apiKey` block of `hardhat.config.ts`, an Alchemy prices key embedded
in a request path in `CardSwap.tsx`, and a WalletConnect `projectId` in
`RainbowkitConfig.tsx`.

**The change.** The three are not alike, and treating them identically would
misplace two of them. The explorer keys are genuinely secret and belong in Hardhat's
variable store beside `PRIVATE_KEY`, read the same way. The Alchemy key is
shipped to browsers by construction, so the change there is to route the price
lookup through a Next.js API handler — the pattern `/api/pinata` already
establishes — and hold the key server-side. The WalletConnect `projectId` is
designed to be public and identifies the application to the relay; moving it to
`NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID` is about being able to run separate
staging and production applications, not about concealment.

**What it unlocks.** Each key can be rotated where it lives, and the repository
becomes something that can be shared without a review pass first.

---

## 7. Gate pair creation in `TokenSwap`

**Today.** `TokenSwap.addPair` is `public` with no modifier, and requires only
that the pair does not already exist. Any address may create any pair at any
rate, and because of the existence check, the first writer of a pair sets the
rate permanently. `addLiquidity` is `onlyOwner`, so funding is restricted while
definition is not.

**The change.** Add `onlyOwner` to `addPair`, matching `addLiquidity`, and add a
rate update path so a pair can be repriced without needing a new contract:

```solidity
function addPair(address token1, address token2, uint256 rate) public onlyOwner
function setRate(address token1, address token2, uint256 rate) external onlyOwner
```

Worth deciding at the same time whether `TokenSwap` is part of the platform's
future at all: it is built and tested but has no address in the frontend, and
its fixed-rate model serves a different purpose from the two constant-product
mechanisms the interface uses. Retiring it is as reasonable an outcome as
gating it.

**What it unlocks.** Alignment between the two halves of the contract's access
control, and a fixed-rate mechanism the platform can operate deliberately.

---

## 8. Attribute liquidity and add slippage bounds

**Today.** `Swap` records liquidity as pool totals — `tokenBalances[token]` and
`ethBalance` — with no per-provider accounting. `removeLiquidity` checks only
that the pool holds the requested amount, so withdrawals are not tied to
deposits. Separately, neither `Swap.swap` nor `FactoryToken.swapToken` accepts a
minimum acceptable output, so both deliver whatever the reserves give when the
transaction is included.

**The change.** Two independent pieces. For liquidity: track shares rather than
totals — `mapping(address => uint256) public shares` plus `totalShares`, minted
on deposit in proportion to the pool and burned on withdrawal — which is what
makes `LiquidityAdded`'s `provider` field meaningful in state rather than only
in the log. For execution: add a `minAmountOut` parameter to both swap
functions, with a `require(amountOut >= minAmountOut)`, and have the interface
derive it from the quote and a user-visible tolerance. A deadline parameter is
the natural companion.

**What it unlocks.** Third-party liquidity provision becomes possible, because a
provider's deposit becomes a claim they hold rather than a contribution to a
common pool. And traders get the outcome they agreed to rather than the outcome
the reserves happened to produce.

---

## 9. Record the ZerePy upstream revision

**Today.** `AIAgent-IDLE` derives from ZerePy — see
[ADR 0001](adr/0001-adopt-zerepy-runtime.md) — and carries no record of which
revision it came from. There is no upstream remote, no submodule, no pinned
commit. Reconciling with later upstream work means comparing trees by hand.

**The change.** Identify the closest upstream commit by comparing the connection
modules and `server/app.py` against ZerePy's history, then record it: add the
upstream remote, note the base commit and the local divergence in the README,
and state the MIT attribution to the Blorm team prominently there — the licence
requires the notice, and the README is where a reader looks for it.

Once the base is recorded, the residual upstream identifiers become tractable:
`pyproject.toml` still declares `name = "ZerePy"`, and `idle.json`'s biography
is still the upstream example's text. Both can be updated to IDLE's own once
there is a recorded base to diff against.

**What it unlocks.** Upstream improvements become a merge rather than an
archaeology exercise, and the attribution obligation is discharged in the
runtime's own repository rather than only in this documentation.

---

## 10. Extend automated testing across the three repositories

**Today.** `SmartContract-IDLE/test/` holds four Hardhat suites —
`IdleToken.test.ts`, `FactoryToken.test.ts`, `Swap.test.ts`, and
`TokenSwap.test.ts`. `ERC20Token` has no suite of its own. Neither
`AIAgent-IDLE` nor `Frontend-IDLE` has an automated suite, and no repository has
continuous integration configured.

**The change.** In order of what each buys: a suite for `ERC20Token` completing
contract coverage; tests for the three API route handlers in the frontend, since
they are pure functions of request and upstream response and are where the
runtime boundary is; a component test for `CreateForm`'s two-transaction
sequence, which is the platform's headline flow; and for the runtime, tests over
`connection_manager`'s registration and dispatch and the ten `ZerePyServer`
routes, which is also the natural point to record which upstream behaviour IDLE
depends on. Then a workflow per repository running `npx hardhat test`,
`npm run lint` with the frontend tests, and `pytest` on push.

**What it unlocks.** Every other item on this list becomes routine. Item 2
redeploys a factory, item 3 adds a function that moves value, item 8 rewrites
liquidity accounting — each is a change to a contract that holds funds, and each
is considerably easier to make with a suite that runs on every commit.

---

## How these relate

Items 1 and 2 come first because they are prerequisites for anything that holds
value: until the deployer credential is under sole control and the allocation
recipient is configurable, no other change to a value-bearing contract can be
made with confidence. Item 3 follows immediately, because it is what makes the
collected fees usable.

Items 4 and 5 are what turn the platform from a demonstration into a service.
One makes the conversational half stay up; the other makes the contract surface
one system rather than two.

Items 6 through 9 are consolidation — each closes a gap between how the system
is written and how it is meant to be operated.

Item 10 is what makes all the rest routine, and it is last only because the
first two items are urgent, not because it is least important. A team that
completes item 10 first will find items 1 through 9 substantially easier.
