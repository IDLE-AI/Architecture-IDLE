# Smart Contracts

The contract set is the platform's system of record. There is no database
anywhere in IDLE-AI: the agent catalogue, each agent's metadata, its ownership,
and its supply are all contract storage, read directly by the browser. This
document describes all five contracts in the set, their state, their functions
and preconditions, their events, and their access control.

Everything below is quoted from `SmartContract-IDLE/contracts/`. Deployed
addresses per network are in [`../07-deployment.md`](../07-deployment.md).

| Contract | Pragma | Role |
|---|---|---|
| `IdleToken` | `^0.8.28` | The platform token, `IDL` |
| `ERC20Token` | `^0.8.24` | The token deployed for each agent |
| `FactoryToken` | `^0.8.24` | Launchpad, registry, and one of three exchanges |
| `Swap` | `^0.8.20` | Constant-product pool between a token and native ETH |
| `TokenSwap` | `^0.8.24` | Fixed-rate exchange between token pairs |

## `IdleToken` — the platform token

`contract IdleToken is ERC20, Ownable`. The constructor takes
`address initialOwner`, calls `ERC20("Idle", "IDL")`, and mints
`1000000000 * 10 ** decimals()` — the entire supply — to that owner. There is no
public sale mechanism in the contract itself; distribution is the owner's to
perform.

### State

| Name | Type | Purpose |
|---|---|---|
| `whitelist` | `mapping(address => bool) public` | Addresses eligible for `claimToken` |
| `_tokenURI` | `string private` | Metadata URI, read through `tokenURI()` |

### Functions

| Function | Access | Preconditions |
|---|---|---|
| `mint(address to, uint256 amount)` | `onlyOwner` | none |
| `burn(uint256 amount)` | `onlyOwner` | `balanceOf(_msgSender()) >= amount` — `"Insufficient balance"` |
| `claimToken(address to, uint256 amount)` | `onlyOwner` | `whitelist[to]` — `"Not in whitelist"`; `balanceOf(owner()) >= amount` — `"Not enough tokens in owner balance"` |
| `addToWhitelist(address _address)` | `onlyOwner` | none |
| `removeFromWhitelist(address _address)` | `onlyOwner` | none |
| `tokenURI()` | `external view` | none |
| `setTokenURI(string memory newURI)` | `onlyOwner` | none |

Events: `TokenBurned(address indexed burner, uint256 amount)`,
`WhitelistUpdated(address indexed user, bool status)`,
`TokenURIUpdated(string newURI)`.

Two properties are worth stating explicitly, because they are easy to assume
otherwise. `burn` is `onlyOwner` **and** burns from `_msgSender()`, so the only
balance that can ever be burned is the owner's own — holders cannot burn, and
the owner cannot burn anyone else's. And `claimToken` is a push, not a pull: it
is called by the owner and moves tokens out of `owner()`'s balance to a
whitelisted address, so the whitelist gates who may receive rather than who may
call.

## `ERC20Token` — the per-agent token

Seventeen lines, and deliberately so:

```solidity
contract ERC20Token is ERC20, Ownable {
    constructor(
        string memory _name,
        string memory _symbol,
        uint256 _initialSupply,
        address _owner
    ) ERC20(_name, _symbol) Ownable(_owner) {
        _mint(_owner, _initialSupply);
    }
}
```

It has no functions of its own beyond what OpenZeppelin's `ERC20` provides. The
entire supply is minted at construction and there is no mint path afterwards, so
an agent token's supply is fixed from the moment it exists — the property
recorded as [ADR 0004](../adr/0004-fixed-supply-per-token.md). Because
`FactoryToken` passes `address(this)` as `_owner`, every agent token is minted
to the factory, not to the creator.

## `FactoryToken` — launchpad and registry

`contract FactoryToken is Ownable(msg.sender)` — the owner is whoever deployed
it. This is the contract that makes IDLE-AI a launchpad.

### State

| Name | Type | Purpose |
|---|---|---|
| `FIXED_TOTAL_SUPPLY` | `uint256 constant` | `1_000_000_000 * 10 ** 18` |
| `idleToken` | `IERC20 public` | The `IDL` contract, set at construction |
| `tokens` | `TokenInfo[] public` | Every agent ever launched, in order |
| `tokenDetails` | `mapping(address => TokenInfo) public` | The same records, keyed by token address |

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

Every launch is written twice — pushed onto `tokens` and assigned into
`tokenDetails` — which is what lets the catalogue be listed in one call and a
single agent be fetched in one call, at the cost of storing each record twice.
The metadata design is [ADR 0005](../adr/0005-on-chain-agent-metadata.md).

### `createTokenWithPayment`

```solidity
function createTokenWithPayment(
    string memory _name,
    string memory _ticker,
    string memory _iconURL,
    string memory _description,
    string memory _Twitter,
    string memory _Website,
    string memory _Behavior,
    uint256 _paymentAmount
) external
```

In order, it:

1. requires `idleToken.allowance(msg.sender, address(this)) >= _paymentAmount` —
   `"IDLE allowance insufficient"`;
2. requires `idleToken.balanceOf(msg.sender) >= _paymentAmount` —
   `"Saldo IDLE tidak cukup"`;
3. calls `idleToken.transferFrom(msg.sender, address(this), _paymentAmount)`;
4. computes `uint256 tokensPerIDLE = 100_000;` and
   `uint256 amountOfTokens = _paymentAmount * tokensPerIDLE;`
5. deploys `new ERC20Token(_name, _ticker, FIXED_TOTAL_SUPPLY, address(this))`,
   so the factory receives the entire 1,000,000,000 supply;
6. pushes the `TokenInfo` and writes `tokenDetails[tokenAddr]`;
7. calls `newToken.transfer(msg.sender, amountOfTokens)` — the creator's
   allocation;
8. calls `newToken.transfer(0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA,
   (amountOfTokens))` — a second allocation, of the same size, to a recipient
   written directly into the source;
9. emits `TokenCreated`.

Three properties of this function shape the whole platform.

**The developer allocation recipient is a literal.** The address in step 8 is
not a variable, not a constructor argument, and not owner-settable — it is
compiled into the bytecode. Changing it requires deploying a new factory on
every network, which is why [`../08-future-work.md`](../08-future-work.md) treats
the rotation of that address and the redeployment of the factory as one item
rather than two.

**The factory retains most of every token.** The creator gets `amountOfTokens`,
the fixed recipient gets the same again, and the remainder of the 1,000,000,000
supply stays with the factory. That remainder is exactly what makes
`swapToken` below able to price anything at all — the factory's own balances are
the liquidity.

**The `IDL` collected has no exit.** `_paymentAmount` is transferred into the
contract and there is no function anywhere in `FactoryToken` that transfers
`IDL` out. The balance accumulates permanently.

### Read functions

`getAllTokens() external view returns (TokenInfo[] memory)` returns the whole
array — this single call is what renders the agent catalogue.
`getTokenByAddress(address)` returns one record from the mapping.
`getTokenByIndex(uint256)` returns one from the array, requiring
`_index < tokens.length` — `"Invalid index"`.

### Exchange functions

`calculateSwap(address fromToken, address toToken, uint256 amountIn) public
view` and `swapToken(address fromToken, address toToken, uint256 amountIn)
external` both price against the factory's own balances:

```solidity
uint256 reserveFrom = IERC20(fromToken).balanceOf(address(this));
uint256 reserveTo = IERC20(toToken).balanceOf(address(this));
amountOut = (amountIn * reserveTo) / (reserveFrom + amountIn);
```

The source comments the formula as `"Sederhana: tidak ada fee, gunakan proporsi
cadangan"` — simple, no fee, using the proportion of the reserves. `swapToken`
additionally requires `fromToken != toToken`, `amountIn > 0`, both reserves
non-zero, `amountOut > 0` — `"Amount too low"` — and an allowance at least
`amountIn`. Neither function takes a minimum-output argument, so the amount
received is whatever the reserves give at execution time.

### Events

`TokenCreated(address indexed owner, address indexed tokenAddress, string name,
string ticker, uint256 totalSupply)` is emitted on every launch.
`TokensBought(address indexed buyer, uint256 amount, uint256 cost)` is declared
but never emitted anywhere in the contract — it is a remnant of a purchase flow
that is not present.

## `Swap` — constant-product pool with native ETH

`IERC20 public immutable IdleToken`, set at construction with
`require(_idleTokenAddress != address(0), "Invalid token address")`. State is
`mapping(address => uint256) public tokenBalances` and `uint256 public
ethBalance`. Throughout, `address(0)` is the sentinel for native ETH.

| Function | Access | Behaviour |
|---|---|---|
| `addLiquidity(address token, uint256 amount) external payable` | open | ETH branch requires `msg.value > 0`; token branch requires `amount > 0`, `msg.value == 0`, and pulls via `transferFrom` |
| `removeLiquidity(address token, uint256 amount) external` | open | requires sufficient recorded liquidity; pays ETH with `payable(msg.sender).transfer(amount)` |
| `calculateSwap(...) public view` | open | `(amountIn * toBalance) / (fromBalance + amountIn)`, requiring both sides non-zero — `"No liquidity"` |
| `swap(address fromToken, address toToken, uint256 amountIn) external payable` | open | requires `fromToken != toToken`, `amountIn > 0`, `amountOut > 0`, and exact `msg.value` on the ETH branch |

Events are `LiquidityAdded`, `LiquidityRemoved`, and `Swapped`, and the first
two carry `address indexed provider`. That is worth reading carefully: the
*event* records who provided liquidity, but the *state* does not. `tokenBalances`
and `ethBalance` are totals per asset, with no per-provider accounting, and
`removeLiquidity` checks only that the pool holds enough — not that the caller
ever deposited. Liquidity in `Swap` is therefore pooled rather than owned.

## `TokenSwap` — fixed-rate pairs

`contract TokenSwap is Ownable(msg.sender)`. State is
`mapping(address => mapping(address => Pair)) public pairs`, where:

```solidity
struct Pair {
    uint256 rate;
    uint256 liquidity1;
    uint256 liquidity2;
}
```

| Function | Access | Notes |
|---|---|---|
| `addPair(address token1, address token2, uint256 rate) public` | **open — no modifier** | requires `pairs[token1][token2].rate == 0` — `"Pair already exists"` |
| `addLiquidity(address token1, address token2, uint256 amount1, uint256 amount2) external` | `onlyOwner` | pulls both sides with `transferFrom` |
| `swap(address tokenIn, address tokenOut, uint256 amountIn) external` | open | requires `pair.rate > 0` and `pair.liquidity2 >= amountOut` |

Pricing is `uint256 amountOut = (amountIn * pair.rate) / (10 ** 18)` — a fixed
rate set when the pair is created, not a curve that responds to trading. Note
the asymmetry in access control: `addLiquidity` is `onlyOwner`, but `addPair`
carries no modifier, so any address may create any not-yet-existing pair at any
rate it chooses, and the `"Pair already exists"` check means the first writer of
a given pair fixes its rate. Events: `Swap`, `PairAdded`, `LiquidityAdded`.

## Three exchange mechanisms, side by side

The set contains three different ways to exchange tokens, and they are
independent of one another. A reader tracing a trade needs to know which is
which:

| Mechanism | Where the liquidity is | Pricing | Handles ETH |
|---|---|---|---|
| `Swap` | Its own `tokenBalances` / `ethBalance` | Constant product | Yes, via `address(0)` |
| `FactoryToken.swapToken` | The factory's own token balances, left over from launches | Constant product | No |
| `TokenSwap.swap` | Per-pair `liquidity1` / `liquidity2` | Fixed `rate` | No |

The frontend uses the first two: the `/swap` page trades `IDL` against ETH
through `Swap`, and the buy/sell controls on an agent's page call
`FactoryToken.calculateSwap` and `swapToken`. `TokenSwap` has a deploy script and
a test suite but no address recorded in the frontend's contract files.

## Testing

`SmartContract-IDLE/test/` contains four Hardhat test files in TypeScript:
`IdleToken.test.ts`, `FactoryToken.test.ts`, `Swap.test.ts`, and
`TokenSwap.test.ts`. `ERC20Token` has no test file of its own; it is exercised
indirectly through `FactoryToken.test.ts`, which must deploy one to test a
launch. The toolchain choice is [ADR 0007](../adr/0007-hardhat-typescript.md),
and test coverage across the three repositories is
[`../08-future-work.md`](../08-future-work.md) item 10.

## Agent token lifecycle

```mermaid
stateDiagram-v2
    [*] --> Described: creator fills the form
    Described --> Paid: approve + createTokenWithPayment
    Paid --> Deployed: factory deploys ERC20Token<br/>(full supply to factory)
    Deployed --> Allocated: transfer to creator<br/>+ equal transfer to hardcoded dev address
    Allocated --> Listed: TokenInfo pushed, TokenCreated emitted
    Listed --> Traded: swapToken over factory reserves
    Traded --> [*]
```

## Contracts the frontend expects that are not here

`Frontend-IDLE/src/contracts/ABI.ts` exports interfaces and addresses for
contracts with no source in `SmartContract-IDLE/contracts/` — a bonding-curve
token, a factory exchange, and an AI interaction contract. What is exported,
what is addressed, and what that implies is set out in
[`../07-deployment.md`](../07-deployment.md).

## Next

- [`../04-flows.md`](../04-flows.md) — these contracts in sequence, end to end.
- [`../05-data-model.md`](../05-data-model.md) — what `TokenInfo` stores and why.
- [`../06-security-model.md`](../06-security-model.md) — access control and value custody.
