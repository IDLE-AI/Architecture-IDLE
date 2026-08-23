# 5. Data Model

IDLE-AI has no database. Every durable fact the platform knows is either
contract storage, a file on the runtime host, or a blob on IPFS. This document
describes each of those, and then the relationship between them — which is where
the most consequential structural fact about the system lives.

## On-chain data

### `FactoryToken.TokenInfo`

The agent record. One is written per launch, and it is the entire description of
an agent as far as the chain is concerned.

| Field | Type | Written from | Notes |
|---|---|---|---|
| `name` | `string` | creator's form | display name |
| `ticker` | `string` | creator's form | the ERC-20 symbol |
| `iconURL` | `string` | `/api/pinata` response | IPFS gateway URL |
| `description` | `string` | creator's form | prose shown in the catalogue |
| `Twitter` | `string` | creator's form | link, unvalidated |
| `Website` | `string` | creator's form | link, unvalidated |
| `Behavior` | `string` | creator's form | the agent's intended character |
| `createdAt` | `uint256` | `block.timestamp` | set by the contract, not the caller |
| `owner` | `address` | `msg.sender` | the creator |
| `totalSupply` | `uint256` | `FIXED_TOTAL_SUPPLY` | always `1_000_000_000 * 10 ** 18` |
| `tokenAddress` | `address` | `address(newToken)` | the deployed ERC-20 |

Three properties of this design are worth drawing out.

**The metadata is on-chain as strings, not behind a URI.** `description`,
`Behavior`, `Twitter`, and `Website` are stored in contract storage in full.
Only the icon is externalised. That is what lets the catalogue render from a
single `getAllTokens()` call with nothing else in the architecture — and it
means storage cost scales with how much text a creator writes, and that a
record, once written, has no update path. There is no setter for any field of
`TokenInfo`.

**Every record is stored twice.** `tokens.push(newTokenInfo)` appends to the
array and `tokenDetails[tokenAddr] = newTokenInfo` writes the mapping, from the
same in-memory struct. The array serves `getAllTokens()` and
`getTokenByIndex()`; the mapping serves `getTokenByAddress()`. Both are paid for
at launch.

**Only three of eleven fields are trustworthy without further checking.**
`createdAt`, `owner`, and `totalSupply` are set by the contract. The other
eight are supplied by the caller and stored verbatim.

### `IdleToken`

`mapping(address => bool) public whitelist` records who may receive a
`claimToken` transfer. `string private _tokenURI` holds a metadata URI, readable
through `tokenURI()` and writable only by the owner. Balances and allowances are
OpenZeppelin's `ERC20` storage.

### `Swap`

`mapping(address => uint256) public tokenBalances` and `uint256 public
ethBalance` — pool totals per asset. There is no per-provider record anywhere in
this contract's storage; the `provider` field exists only on the emitted events.
Liquidity in `Swap` is therefore an amount the pool holds, not a claim anyone
owns.

### `TokenSwap`

`mapping(address => mapping(address => Pair)) public pairs`, where each `Pair`
holds `rate`, `liquidity1`, and `liquidity2`. The nesting is directional: the
pair `(A, B)` and the pair `(B, A)` are separate entries with separate rates and
separate liquidity, and `swap` only ever reads `pairs[tokenIn][tokenOut]`.

### `ERC20Token`

Standard `ERC20` storage and an `Ownable` owner. The factory is the owner and
the initial holder of the whole supply.

## Off-chain data: the agent configuration

An agent, as the runtime understands it, is a JSON file in `agents/`. Here is
`idle.json` in full — it is short, and it is the clearest single artefact of
what an IDLE agent actually is:

```json
{
  "name": "IDLE AI",
  "bio": [
    "You are IDLE, the example agent created to showcase the capabilities of ZerePy.",
    "You don't know how you got here, but you're here to have a good time and learn everything you can.",
    "You are naturally curious, and ask a lot of questions."
  ],
  "traits": ["Curious", "Creative", "Innovative", "Funny"],
  "examples": ["This is an example tweet.", "This is another example tweet."],
  "example_accounts": ["0xAlvaro"],
  "loop_delay": 900,
  "config": [
    {
      "name": "openai",
      "model": "gpt-4o"
    }
  ],
  "tasks": [],
  "use_time_based_weights": false,
  "time_based_multipliers": {}
}
```

| Field | Purpose |
|---|---|
| `name` | Identifies the agent; this is the value `/agents/{name}/load` takes |
| `bio` | Lines of character description, composed into the system prompt |
| `traits` | Adjectives folded into the same prompt |
| `examples` | Sample outputs used to shape style |
| `example_accounts` | Accounts used as style references |
| `loop_delay` | Seconds between iterations of the agent loop |
| `config` | Which connections to instantiate, and their per-connection settings |
| `tasks` | The actions the loop performs, with weights |
| `use_time_based_weights` | Whether task weights vary with time of day |
| `time_based_multipliers` | The multipliers applied when they do |

The schema is upstream ZerePy's; see
[`03-components/agent-runtime.md`](03-components/agent-runtime.md). Two of the
values above describe the platform agent as it currently stands: the `bio`
retains ZerePy's example text, and `tasks` is empty, so the loop — scheduled
every 900 seconds — has nothing to perform. The agent responds when prompted;
it does not act on its own.

## IPFS

Agent icons only. `CreateForm` posts the file to `POST /api/pinata`, which
uploads it with the server-held Pinata JWT and returns a gateway URL of the form
`https://gateway.pinata.cloud/ipfs/{IpfsHash}`. That URL is what the creator's
transaction writes into `TokenInfo.iconURL`. The chain stores the string; IPFS
stores the bytes.

## Where data lives

| Data | Location | Durability | Who can change it |
|---|---|---|---|
| Agent metadata (`TokenInfo`) | Contract storage, per network | Permanent, per chain | Nobody — no setter exists |
| Token balances and allowances | Contract storage | Permanent | Holders, by transacting |
| `IDL` collected at launch | `FactoryToken` balance | Permanent | Nobody — no withdrawal function |
| Pool liquidity | `Swap` / `TokenSwap` storage | Until withdrawn | Anyone, for `Swap` |
| Agent icons | IPFS via Pinata | While pinned | Whoever holds the Pinata account |
| Agent configuration | JSON files on the runtime host | Until the host changes | The Agent Operator |
| Loaded agent and loop state | Runtime process memory | Until restart | The Agent Operator |
| Conversation history | Nowhere | Not retained | — |
| Provider credentials | Runtime host environment | — | The Agent Operator |

Two rows deserve emphasis. Conversation history is genuinely not stored: the
`/chat` endpoint takes a prompt and returns a response, and neither the browser
nor the runtime persists the exchange. And the loaded agent lives in a single
in-memory `ServerState`, so the runtime serves one agent configuration at a
time, process-wide.

## How the two halves relate

An agent exists twice in this system, and the two records are not connected.

On-chain, an agent is a `TokenInfo` — including a `Behavior` string that the
creator wrote to describe how their agent should act. On the runtime host, an
agent is a JSON file with a `bio`, `traits`, `config`, and `tasks`. **Nothing
carries the first into the second.** The runtime never reads a contract; no
contract writes to the runtime; and `POST /api/agent` loads a configuration
*by name from the runtime's own `agents/` directory*, not from the chain.

The practical consequence is that a creator's `Behavior` text is stored,
displayed, and permanent, but it does not configure anything. Every conversation
served by `/api/chat` is answered by whichever configuration the runtime has
loaded — in the current deployment, the platform's own single agent.

This is the seam between the token layer and the AI layer, and it is why
[`02-containers.md`](02-containers.md) describes the two halves as meeting only
in the Web Application. Closing it — deriving a runtime configuration from the
on-chain record, so that launching an agent provisions one — is the change that
would make each launched token correspond to a distinct running agent. It is
taken up in [`08-future-work.md`](08-future-work.md).

## Next

- [`06-security-model.md`](06-security-model.md) — who can write what, and which
  credentials guard each store above.
