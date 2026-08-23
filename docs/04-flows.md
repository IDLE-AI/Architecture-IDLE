# 4. End-to-End Flows

The preceding documents describe the system by structure. This one describes it
by sequence: six paths a user can take through IDLE-AI, from the first click to
the settled state. Together they cover everything the platform does.

Components are named as they appear in `Frontend-IDLE/src/components/`;
contract functions are named as they appear in
[`03-components/smart-contracts.md`](03-components/smart-contracts.md).

---

## 1. Launching an agent

This is the flow the whole platform exists to serve, and the only one that
creates new on-chain state beyond a balance change.

The creator fills the form at `/agents/create`, driven by `CreateForm`. The
icon is uploaded first: the file goes to `POST /api/pinata`, which uploads it
server-side and returns a gateway URL. That URL, along with the name, ticker,
description, links, and behaviour text, becomes the arguments to the launch.

Payment is two transactions, because ERC-20 payment always is. First
`IdleToken.approve` authorises the factory to spend the creator's `IDL`. Then
`FactoryToken.createTokenWithPayment` runs the launch: it verifies the allowance
and balance, pulls the payment, deploys a brand-new `ERC20Token` with the entire
fixed supply minted to the factory, records the agent in both `tokens` and
`tokenDetails`, sends the creator their allocation, sends an equal allocation to
a fixed address, and emits `TokenCreated`.

```mermaid
sequenceDiagram
    autonumber
    actor C as Creator
    participant WA as Web Application
    participant PN as Pinata / IPFS
    participant IT as IdleToken
    participant FT as FactoryToken
    participant NT as new ERC20Token

    C->>WA: describe the agent at /agents/create
    WA->>PN: POST /api/pinata (icon)
    PN-->>WA: iconURL

    C->>IT: approve(FactoryToken, paymentAmount)
    C->>FT: createTokenWithPayment(name, ticker, iconURL,<br/>description, Twitter, Website, Behavior, paymentAmount)
    FT->>IT: transferFrom(creator, factory, paymentAmount)
    FT->>NT: deploy ERC20Token(name, ticker,<br/>1_000_000_000e18, factory)
    FT->>FT: push TokenInfo, write tokenDetails
    FT->>C: transfer(amountOfTokens)
    FT->>FT: transfer(hardcoded dev address, amountOfTokens)
    FT-->>WA: TokenCreated event
```

Three facts about what just happened, stated plainly because they determine the
economics of every launch.

`amountOfTokens` is `_paymentAmount * 100_000`, so the creator's share of their
own agent's token is set entirely by how much `IDL` they chose to pay — the
supply is constant, but the float is not.

The transfer at step 10 goes to `0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA`, a
literal in the contract source, and it is the same size as the creator's
allocation. Because it is compiled into the deployed bytecode, changing it means
deploying a new factory. See
[`06-security-model.md`](06-security-model.md) and
[`08-future-work.md`](08-future-work.md) item 2.

The `IDL` collected at step 6 stays in the factory. There is no function that
moves it out — [`08-future-work.md`](08-future-work.md) item 3. Everything not
allocated in steps 9 and 10 also stays with the factory, which is what gives
flow 4 its liquidity.

---

## 2. Browsing agents

`/agents` renders the catalogue, and it does so from a single contract read:
`AgentsCard` calls `getAllTokens()` on the factory for the connected chain and
receives the entire `TokenInfo[]` array in one response. `Explore3DCard` on the
landing page reads the same function. Selecting an agent routes to
`/agents/[ca]`, where the address in the path is passed to `getTokenByAddress`.

```mermaid
sequenceDiagram
    autonumber
    actor T as Trader
    participant WA as Web Application
    participant FT as FactoryToken

    T->>WA: open /agents
    WA->>FT: getAllTokens()
    FT-->>WA: TokenInfo[]
    WA-->>T: catalogue with icons from IPFS

    T->>WA: select an agent
    WA->>FT: getTokenByAddress(ca)
    FT-->>WA: TokenInfo
    WA-->>T: detail page at /agents/[ca]
```

No indexer, no database, no backend query. The catalogue is a contract call, and
the reason it can be is [ADR 0005](adr/0005-on-chain-agent-metadata.md). The cost
is that the read returns every agent ever launched, growing with the array.

---

## 3. Chatting with an agent

The only flow that touches the Agent Runtime, and the only one with no chain
involvement at all.

`AgentModal` first posts to `/api/agent` with the agent's name, which causes the
runtime to load that configuration and its connections. Each message afterwards
posts to `/api/chat`. Both route handlers run server-side and forward across the
tunnel to the runtime, so the browser talks only to its own origin.

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant AM as AgentModal
    participant API as Next.js API routes
    participant AR as Agent Runtime

    U->>AM: open the chat
    AM->>API: POST /api/agent { agent }
    API->>AR: POST /agents/{name}/load
    AR-->>API: { status }
    API-->>AM: { content: status }

    U->>AM: send a message
    AM->>API: POST /api/chat { message }
    API->>AR: POST /chat { prompt }
    AR-->>API: { response }
    API-->>AM: { content: response }
    AM-->>U: reply
```

The runtime loads one agent at a time into a single `ServerState`, so the loaded
agent is process-wide rather than per-conversation. Nothing in this sequence
reads the chain: the agent that answers is the JSON configuration on the runtime
host, not the `Behavior` string stored in `TokenInfo` — see
[`05-data-model.md`](05-data-model.md).

---

## 4. Trading an agent token

`BuySell` on an agent's page quotes and executes against the factory's own
balances. It reads `calculateSwap` for the quote — in both directions, so the
interface can show buy and sell — then, on submission, sends `approve` on the
token being spent followed by `swapToken` on the factory.

```mermaid
sequenceDiagram
    autonumber
    actor T as Trader
    participant BS as BuySell
    participant FT as FactoryToken
    participant TK as agent ERC20Token

    T->>BS: enter an amount
    BS->>FT: calculateSwap(fromToken, toToken, amountIn)
    FT-->>BS: amountOut quote

    T->>TK: approve(FactoryToken, amountIn)
    T->>FT: swapToken(fromToken, toToken, amountIn)
    FT->>FT: reserves = balanceOf(this) for both sides
    FT->>FT: amountOut = amountIn * reserveTo / (reserveFrom + amountIn)
    FT->>T: transfer(amountOut)
```

Because the reserves are the factory's own balances, the tokens left over from
every launch are what a trade prices against. `swapToken` takes no
minimum-output argument, so the executed amount is whatever the reserves give
when the transaction lands rather than the quoted figure —
[`08-future-work.md`](08-future-work.md) item 8.

---

## 5. Swapping IDL and ETH

Obtaining `IDL` in the first place uses a different contract. `CardSwap` works
against `Swap`, which holds a pool of a token and native ETH and uses
`address(0)` wherever a function needs to mean "ETH".

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant CS as CardSwap
    participant SW as Swap
    participant IT as IdleToken

    U->>CS: enter an amount
    CS->>SW: ethBalance() / tokenBalances(token)
    CS->>SW: calculateSwap(fromToken, toToken, amountIn)
    SW-->>CS: amountOut quote

    alt paying with IDL
        U->>IT: approve(Swap, amountIn)
        U->>SW: swap(IDL, address(0), amountIn)
        SW->>U: payable(msg.sender).transfer(amountOut)
    else paying with ETH
        U->>SW: swap(address(0), IDL, amountIn) with msg.value
        SW->>U: IERC20(IDL).transfer(amountOut)
    end
```

The same contract also takes liquidity: `Airdrop` calls `approve` then
`addLiquidity` on `Swap`. Deposits are recorded as pool totals in
`tokenBalances` and `ethBalance` rather than against the depositor, so
`removeLiquidity` checks only that the pool holds enough — see
[`06-security-model.md`](06-security-model.md).

---

## 6. Switching network

Every address in the interface is chain-dependent, so switching networks
switches which deployment the user is looking at.

`SwitchChain` reads `chains` from wagmi's `useSwitchChain()` — the same three
registered in `getDefaultConfig` — and calls `switchChain({ chainId })` on
selection. The wallet prompts; on confirmation the new `chainId` propagates
through `useAccount()`, and each page's effect re-resolves its contract
addresses. The component also carries faucet links, since all three are
testnets.

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant SC as SwitchChain
    participant W as Wallet
    participant P as Page
    participant FT as FactoryToken (new chain)

    U->>SC: choose a network
    SC->>W: switchChain({ chainId })
    W-->>U: confirm the switch
    W-->>P: chainId changes via useAccount()
    P->>P: effect re-resolves the address set
    P->>FT: getAllTokens() on the new deployment
    FT-->>P: TokenInfo[] for that chain
```

Nothing carries across the switch. Each network has its own factory, its own
catalogue, and its own liquidity, so an agent launched on one chain does not
exist on another — [ADR 0006](adr/0006-four-testnet-deployment.md). Manta
Pacific has deployed addresses but is not among the three registered chains, so
it cannot be reached from this control;
[`07-deployment.md`](07-deployment.md) sets out the full picture.

## Next

- [`05-data-model.md`](05-data-model.md) — what these flows write, and where.
