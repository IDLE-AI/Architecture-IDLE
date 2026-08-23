# IDLE-AI Architecture Documentation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a standalone architecture documentation repository describing the shipped IDLE-AI system as-is, for a public / portfolio / investor audience, without modifying any application source code.

**Architecture:** A GitHub-native Markdown repository in C4-lite structure — `README.md` as a self-contained front door, `docs/01..08` for depth, `docs/adr/` for ten retrospective decision records. Diagrams are Mermaid fenced blocks. `tools/verify-docs.sh` enforces structural guarantees on every task, including a whitelist check so no contract address can appear that is not present in the source repositories, and a credential guard so the leaked deployer key can never be reproduced.

**Tech Stack:** Markdown, Mermaid, Bash, git. No build tooling.

**Spec:** `docs/superpowers/specs/2026-08-23-idle-ai-architecture-docs-design.md`

## Global Constraints

- **No application source is modified.** `AIAgent-IDLE`, `SmartContract-IDLE`, and `Frontend-IDLE` are read-only inputs.
- **Language: English.** Diagrams: Mermaid only, in ` ```mermaid ` blocks.
- **Every identifier is verbatim** from the source repositories.
- **No invented contract addresses.** Only addresses present in `Frontend-IDLE/src/contracts/` or `Frontend-IDLE/src/config/` may appear. Enforced by `tools/verify-docs.sh` check 5.
- **The deployer private key is never reproduced.** The documentation describes the exposure; it does not copy the credential. Enforced by `tools/verify-docs.sh` check 6, which fails the build if the key's hex prefix appears anywhere.
- **ZerePy attribution is mandatory and prominent.** Any document describing the agent runtime states that it derives from ZerePy (MIT, Blorm) before describing its design.
- **Tone is descriptive and forward-looking.** Findings are stated as current properties in `06-security-model.md` and as directions of travel in `08-future-work.md`. Never a defect list.
- **No placeholders.** No `TBD`, `TODO`, `FIXME`, `XXX`.

## Source Repositories

```bash
export IDLE_SRC="$HOME/developer/.idle-src"
mkdir -p "$IDLE_SRC"
git clone --depth 1 https://github.com/IDLE-AI/AIAgent-IDLE.git       "$IDLE_SRC/AIAgent-IDLE"
git clone --depth 1 https://github.com/IDLE-AI/SmartContract-IDLE.git "$IDLE_SRC/SmartContract-IDLE"
git clone --depth 1 https://github.com/IDLE-AI/Frontend-IDLE.git      "$IDLE_SRC/Frontend-IDLE"
```

## Established Facts

Verified against the source at plan time.

### `IdleToken.sol` (Solidity 0.8.28)

`contract IdleToken is ERC20, Ownable`. Constructor `IdleToken(address initialOwner)` calls `ERC20("Idle", "IDL")` and mints `1000000000 * 10 ** decimals()` to `initialOwner`.

State: `mapping(address => bool) public whitelist`, `string private _tokenURI`.

Functions: `mint(address to, uint256 amount) external onlyOwner`; `burn(uint256 amount) external onlyOwner` (requires sufficient balance, emits `TokenBurned`); `claimToken(address to, uint256 amount) external onlyOwner` (requires `whitelist[to]`, transfers from `owner()`); `addToWhitelist(address)` and `removeFromWhitelist(address)`, both `onlyOwner`, emitting `WhitelistUpdated`; `tokenURI() external view returns (string memory)`; `setTokenURI(string memory newURI) external onlyOwner` emitting `TokenURIUpdated`.

Note that `burn` is `onlyOwner` and burns from `_msgSender()`, so only the owner can burn, and only their own balance.

### `ERC20Token.sol` (Solidity ^0.8.24)

`contract ERC20Token is ERC20, Ownable`. Constructor takes `(string _name, string _symbol, uint256 _initialSupply, address _owner)` and mints the full supply to `_owner`. Seventeen lines; no other functions.

### `FactoryToken.sol` (Solidity ^0.8.24, 187 lines)

`contract FactoryToken is Ownable(msg.sender)`.

State: `uint256 constant FIXED_TOTAL_SUPPLY = 1_000_000_000 * 10 ** 18`; `IERC20 public idleToken`; `TokenInfo[] public tokens`; `mapping(address => TokenInfo) public tokenDetails`.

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

Events: `TokenCreated(address indexed owner, address indexed tokenAddress, string name, string ticker, uint256 totalSupply)`; `TokensBought(address indexed buyer, uint256 amount, uint256 cost)` — declared but never emitted.

Constructor: `constructor(address _idleTokenAddress)` sets `idleToken`.

`createTokenWithPayment(string _name, string _ticker, string _iconURL, string _description, string _Twitter, string _Website, string _Behavior, uint256 _paymentAmount) external`:

- requires `idleToken.allowance(msg.sender, address(this)) >= _paymentAmount` ("IDLE allowance insufficient")
- requires `idleToken.balanceOf(msg.sender) >= _paymentAmount` ("Saldo IDLE tidak cukup")
- `idleToken.transferFrom(msg.sender, address(this), _paymentAmount)`
- `uint256 tokensPerIDLE = 100_000; uint256 amountOfTokens = _paymentAmount * tokensPerIDLE;`
- deploys `new ERC20Token(_name, _ticker, FIXED_TOTAL_SUPPLY, address(this))` — the factory holds the full supply
- pushes a `TokenInfo` and writes `tokenDetails[tokenAddr]`
- `newToken.transfer(msg.sender, amountOfTokens)`
- `newToken.transfer(0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA, (amountOfTokens))` — a hardcoded recipient receiving an amount equal to the creator's
- emits `TokenCreated`

Read functions: `getAllTokens()`, `getTokenByAddress(address)`, `getTokenByIndex(uint256)`.

Exchange functions on the factory's own balances: `calculateSwap(address fromToken, address toToken, uint256 amountIn) public view` and `swapToken(address fromToken, address toToken, uint256 amountIn) external`, both pricing `amountOut = (amountIn * reserveTo) / (reserveFrom + amountIn)` where reserves are `IERC20(...).balanceOf(address(this))`. Comment in source: "Sederhana: tidak ada fee, gunakan proporsi cadangan".

There is **no** function that withdraws the collected `IDL`.

### `Swap.sol` (Solidity ^0.8.20, 114 lines)

`IERC20 public immutable IdleToken`, `mapping(address => uint256) public tokenBalances`, `uint256 public ethBalance`. Constructor requires a non-zero token address.

`addLiquidity(address token, uint256 amount) external payable`, `removeLiquidity(address token, uint256 amount) external`, `calculateSwap(...) public view`, `swap(address fromToken, address toToken, uint256 amountIn) external payable`. `address(0)` is the ETH sentinel; pricing is `(amountIn * toBalance) / (fromBalance + amountIn)`. ETH is paid out with `payable(msg.sender).transfer(amount)`.

Events carry `address indexed provider` / `address indexed user`, but liquidity is tracked per token, not per provider.

### `TokenSwap.sol` (Solidity ^0.8.24, 68 lines)

`contract TokenSwap is Ownable(msg.sender)`. `struct Pair { uint256 rate; uint256 liquidity1; uint256 liquidity2; }`, `mapping(address => mapping(address => Pair)) public pairs`.

`addPair(address token1, address token2, uint256 rate) public` — requires the pair not to exist; **not** access-controlled. `addLiquidity(...) external onlyOwner`. `swap(address tokenIn, address tokenOut, uint256 amountIn) external` prices `amountOut = (amountIn * pair.rate) / (10 ** 18)` — a fixed rate, not a curve.

### Contract toolchain

`hardhat.config.ts`: `solidity: "0.8.28"`, `PRIVATE_KEY` read via `vars.get`. Networks: `localhost` (31337), `hardhat` (31337), `mantaPacificTestnet` (3441006), `sonicTestnet` (57054), `sepolia` (11155111), `opencampus` (656476). The `etherscan.apiKey` block hardcodes explorer keys for `sonicTestnet` and `sepolia`, with `customChains` entries for all four testnets.

Tests: `test/IdleToken.test.ts`, `test/FactoryToken.test.ts`, `test/Swap.test.ts`, `test/TokenSwap.test.ts`. Deploy scripts: `scripts/deploy_IdleToken.ts`, `deploy_FactoryToken.ts`, `deploy_Swap.ts`, `deploy_TokenSwap.ts`. Ignition directory present.

`deploy.txt` at the repository root contains a `forge create` command carrying a raw private key, an Alchemy RPC key, and an Etherscan key, committed in `559ce36`. The command targets `src/Scm2.sol:SupplyChainManagement`, a contract that does not exist in this repository. **Describe this file's existence and consequences; never reproduce its contents.**

### Deployed addresses (`Frontend-IDLE/src/contracts/`)

| Export | Address | File |
|---|---|---|
| `TokenAddress` | `0xbE2097440Fb3bCbbF529b53DaC993B6F22CB09f6` | `Token.ts` |
| `TokenAddressManta` | `0xdBFFbFE94E21Ab4ff2397f4425511f6e1908625D` | `Token.ts` |
| `TokenAddressSonic` | `0x1CA16cb7E040b4a2c1BA7B44bc508776e348EF9d` | `Token.ts` |
| `FactoryTokenAddress` | `0xC6Ed35c1577029d7888259CC3FFAA13071156537` | `FactoryToken.ts` |
| `FactoryTokenAddressManta` | `0x1EeD30A26C683e747e9661D71614bd1db5aD2111` | `FactoryToken.ts` |
| `FactoryTokenAddressSonic` | `0x05b9D08a2EBE670B506c667886e338187F7e1efa` | `FactoryToken.ts` |
| `FactoryTokenAddressEDUChainTestnet` | `0x608a23Fab08dE9f305A574C5b7C9E8BD694709e4` | `FactoryToken.ts` |
| `swapAddress` | `0x9d2de8DD1ef4fc2917a8d4D110eA6042Fc09f3b4` | `Swap.ts` |
| `swapAddressSonic` | `0x09c9078bA0d857c393f532FA67d442E7E92eF356` | `Swap.ts` |
| `swapAddressEDUChainTestnet` | `0x6f672cDCb715bdE68AEEE704EFBBD6fD734e40eB` | `Swap.ts` |
| `IDLE_TOKEN_ADDRESS` | `0xC448a7c8bF21A30B3ff292462a6526fE59d831cB` | `ABI.ts` |
| `FACTORY_EXCHANGE_ADDRESS` | `0x116Aac1D95f32D699ABaf48a781BE83b8c4F8b43` | `ABI.ts` |
| `AI_INTERACTION_ADDRESS` | `0x10a136A17F28bcF1e532dC19e592728E4571a655` | `ABI.ts` |
| Hardcoded dev recipient | `0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA` | `FactoryToken.sol` |

`ABI.ts` also exports `BONDING_CURVE_TOKEN_ABI`, `FACTORY_EXCHANGE_ABI`, and `ERC20_ABI`. No `BondingCurveToken`, `FactoryExchange`, or `AIInteraction` source exists in `SmartContract-IDLE/contracts/`.

### Agent runtime (`AIAgent-IDLE`)

Poetry project; `pyproject.toml` declares `name = "ZerePy"`, `version = "0.1.0"`, `description = "A launch-pad for AI agents"`, authors from Blorm, MIT licence, `python = ">=3.10,<3.11"`. Optional `server` extra pulls `fastapi` and `uvicorn`.

`src/` contains `cli.py`, `agent.py`, `connection_manager.py`, `action_handler.py`, `prompts.py`, `types/`, `constants/networks.py`, `constants/abi.py`, and `server/app.py` + `server/client.py`.

Twenty-two connection modules in `src/connections/`: `allora`, `anthropic`, `base`, `discord`, `echochambers`, `eternalai`, `ethereum`, `evm`, `farcaster`, `galadriel`, `goat`, `groq`, `hyperbolic`, `monad`, `ollama`, `openai`, `perplexity`, `solana`, `sonic`, `together`, `twitter`, `xai` — plus `base_connection.py` as the abstract base.

`src/server/app.py` (236 lines) defines `ActionRequest`, `ConfigureRequest`, `PromptRequest`, `ServerState`, and **`ZerePyServer`**, with routes for root status, `/chat`, listing agents, `/agents/{name}/load`, listing connections, agent actions, start, stop, connection configuration, and connection status. `ServerState` runs the agent loop on a background thread.

`agents/` holds `IDLE AI.json`, `idle.json`, `general.json`, `example.json`, `starter.json`, `eternalai-example.json`. `idle.json` sets `"name": "IDLE AI"`, a `bio` that still reads "the example agent created to showcase the capabilities of ZerePy", traits `Curious, Creative, Innovative, Funny`, `loop_delay: 900`, a single `config` entry for `openai` with `model: gpt-4o`, and an empty `tasks` array.

`src/constants/networks.py` defines `SONIC_NETWORKS` (mainnet/testnet/custom) and `EVM_NETWORKS` including `ethereum` (chain 1) and `base` (chain 8453).

A `Dockerfile` and `replit.nix` are present at the repository root.

### Frontend (`Frontend-IDLE`)

Next.js App Router. Routes:

| Route | File |
|---|---|
| `/` | `src/app/page.tsx` |
| `/agents` | `src/app/agents/page.tsx` |
| `/agents/[ca]` | `src/app/agents/[ca]/page.tsx` |
| `/agents/[ca]/chat` | `src/app/agents/[ca]/chat/page.tsx` |
| `/agents/create` | `src/app/agents/create/page.tsx` |
| `/agents/create-test` | `src/app/agents/create-test/page.tsx` |
| `/airdrop` | `src/app/airdrop/page.tsx` |
| `/profile/[address]` | `src/app/profile/[address]/page.tsx` |
| `/studio` | `src/app/studio/page.tsx` |
| `/swap` | `src/app/swap/page.tsx` |
| `POST /api/chat` | `src/app/api/chat/route.ts` |
| `POST /api/agent` | `src/app/api/agent/route.ts` |
| `POST /api/pinata` | `src/app/api/pinata/route.ts` |

`src/config/RainbowkitConfig.tsx` calls `getDefaultConfig` with `appName: "IDLE"`, a hardcoded `projectId`, `ssr: true`, and `chains: [sepolia, EDUChainTestnetNetwork, SonicNetwork]`. `EDUChainTestnetNetwork` is chain `656476`; `SonicNetwork` is chain `57054` and — worth quoting exactly — its `nativeCurrency.name` reads `"Manta Pacific Sepolia Testnet"` while its symbol is `"S"`. Manta and Xellar Kit configuration is present but commented out.

`src/config/chain.ts` exports `MantaPacificNetwork` (3441006), `SonicNetwork` (57054), and `LiskNetwork` (4202); the active wallet config does not import from this file.

`/api/chat` POSTs `{ prompt }` to a hardcoded `https://<subdomain>.ngrok-free.app/chat` and returns `data.response`. `/api/agent` POSTs to `https://<subdomain>.ngrok-free.app/agents/{agent}/load` and returns `data.status`. Both catch errors and respond `500 { error: "Failed to generate response" }`. The ngrok hostname is committed in both files.

Dependencies include `@rainbow-me/rainbowkit`, `@xellar/kit`, `wagmi`, `@tanstack/react-query`, `formik`, `pinata-web3`, `ollama`, `chart.js`, `recharts`, `lightweight-charts`, `framer-motion`, `moment`, `react-dropzone`, and Radix UI primitives.

`src/components/CardSwap.tsx` fetches `https://api.g.alchemy.com/prices/v1/<key>/tokens/by-symbol?symbols=ETH` with the API key embedded in the path — the same key that appears in `deploy.txt`.

Components include `CreateForm`, `AgentModal`, `AgentsCard`, `BuySell`, `BondingProggress`, `TokenChart`, `ChartDummy`, `Airdrop`, `Roadmap`, `SwitchChain`, `NetworkTest`, `WalletButton`, `Hero`, `Hero2`, `Hero3`, `ElizaParallax`, `MeteorMock`, `CardSwap`, `Explore3DCard`, `HookTypewriter`, `DivBorder`, `Header`, `Footer`.

### Findings to document

Ordered as they appear in `08-future-work.md`:

1. Deployer credential committed in `deploy.txt`; corresponding address has Base mainnet history. **Describe, never reproduce.**
2. That address is hardcoded in `FactoryToken.createTokenWithPayment` as the developer allocation recipient, so changing it requires redeployment.
3. `FactoryToken` has no withdrawal path for collected `IDL`.
4. `/api/chat` and `/api/agent` target a hardcoded free-tier ngrok hostname.
5. `ABI.ts` references `BondingCurveToken`, `FactoryExchange`, and `AIInteraction` contracts absent from the contract repository.
6. Explorer keys hardcoded in `hardhat.config.ts`; Alchemy key in `CardSwap.tsx`; WalletConnect `projectId` hardcoded in `RainbowkitConfig.tsx`.
7. `TokenSwap.addPair` is callable by anyone at any rate.
8. `Swap` tracks liquidity per token rather than per provider; neither `Swap` nor `FactoryToken.swapToken` accepts a minimum output.
9. `AIAgent-IDLE` carries no record of which ZerePy revision it forked from.
10. Contract tests exist for four contracts; `ERC20Token` has none, and neither the agent runtime nor the frontend has an automated suite.

---

## File Structure

| Path | Responsibility |
|---|---|
| `README.md` | Self-contained front door |
| `docs/01-context.md` | Actors and external systems |
| `docs/02-containers.md` | Three deployables and their protocols |
| `docs/03-components/smart-contracts.md` | Five contracts in full |
| `docs/03-components/agent-runtime.md` | ZerePy attribution, then the IDLE layer |
| `docs/03-components/web-app.md` | Routes, chain config, API routes |
| `docs/04-flows.md` | Six end-to-end sequence diagrams |
| `docs/05-data-model.md` | On-chain metadata, agent JSON, IPFS |
| `docs/06-security-model.md` | Trust boundaries and current properties |
| `docs/07-deployment.md` | Four networks, address book, divergences |
| `docs/08-future-work.md` | Ten-item roadmap |
| `docs/adr/` | Index plus ten records |
| `tools/verify-docs.sh` | Six structural checks |
| `tools/known-addresses.txt` | Address whitelist |

---

### Task 1: Scaffolding and verification tooling

**Files:** Create `tools/verify-docs.sh`, `tools/known-addresses.txt`, `.gitignore`, `docs/adr/README.md`

**Interfaces:**
- Consumes: nothing.
- Produces: `bash tools/verify-docs.sh` exiting 0 when all six checks pass. Every later task runs it.

- [ ] **Step 1: Write the verification script**

Copy `tools/verify-docs.sh` from the `wearelazydev-architecture` repository if available, then add check 6 below. If it is not available, write the five checks described in that repository's script — placeholder scan, code-fence balance, mermaid opener validity, internal link resolution, and address whitelisting — reading `.md` files excluding `./.git/*` and `./docs/superpowers/*`, writing scratch output to `.verify/`, and exiting 1 on any failure.

Check 6 is new and specific to this repository:

```bash
echo "==> 6. Deployer credential is not reproduced"
# The leaked key must never appear in the documentation. Match on a
# distinctive prefix rather than storing the whole value here.
if docs | xargs grep -nil 'b2a4beeb5db5eb35' > "$OUT/credential.txt" 2>/dev/null; then
  echo "FAIL: leaked deployer key present in documentation"
  cat "$OUT/credential.txt"
  fail=1
else
  echo "    OK"
fi
```

- [ ] **Step 2: Write the address whitelist**

`tools/known-addresses.txt` contains, one per line, each address from the **Deployed addresses** table in this plan followed by two spaces and its export name, plus `0x0000000000000000000000000000000000000000  ETH sentinel`. Head the file with a comment stating that every entry is copied from `Frontend-IDLE/src/contracts/` or `FactoryToken.sol`, and that nothing may be added that is not in those sources.

- [ ] **Step 3: Write `.gitignore`**

```text
.verify/
.DS_Store
```

- [ ] **Step 4: Write the ADR index**

`docs/adr/README.md` explains that the records are retrospective and follow Context → Decision → Consequences, then indexes ten rows linking to the filenames listed in Tasks 12 and 13.

- [ ] **Step 5: Run it**

```bash
chmod +x tools/verify-docs.sh
bash tools/verify-docs.sh
```

Expected: checks 1, 2, 3, 5, 6 pass; check 4 fails with exactly ten broken ADR links, proving the link checker works.

- [ ] **Step 6: Commit**

```bash
git add tools/ .gitignore docs/adr/README.md
git commit -m "chore: add documentation verification tooling and ADR index"
```

**Tracking invariant for all later tasks:** every broken link must point at a file a later task creates. The count reaches zero at Task 13. It may rise as documents forward-reference each other; it must never include a link to a file no task will write.

---

### Task 2: System context (`docs/01-context.md`)

**Files:** Create `docs/01-context.md`

**Interfaces:**
- Consumes: Task 1's script.
- Produces: canonical names **Creator**, **Trader**, **Agent Operator**, and external systems **LLM Providers**, **Social Platforms**, **EVM Testnets**, **IPFS (Pinata)**, **Wallet**.

- [ ] **Step 1: Write the document**

Cover: IDLE-AI is a launchpad where a creator describes an AI agent, pays in `IDL`, and receives a tradable ERC-20 for that agent; the agent runs on an adopted runtime and is reachable as a chat.

Actors: *Creator* (describes and funds an agent, receives an allocation), *Trader* (buys and sells agent tokens), *Agent Operator* (runs the agent runtime and its connections — in the current deployment this is the platform itself).

External systems, each with what it provides: *LLM Providers* (OpenAI, Anthropic, Groq, Together, Ollama, XAI, EternalAI, Galadriel, Hyperbolic, Perplexity, Allora), *Social Platforms* (Twitter/X, Farcaster, Discord, Echochambers), *EVM Testnets* (Sepolia 11155111, EDU Chain 656476, Sonic 57054, Manta Pacific 3441006), *IPFS via Pinata* (agent icons and metadata), *Wallet* (RainbowKit/WalletConnect).

System boundary: inside are the three deployables; outside are the providers, platforms, chains, IPFS, and wallet.

Diagram:

````markdown
```mermaid
flowchart TB
    creator["Creator<br/><i>launches an agent</i>"]
    trader["Trader<br/><i>buys and sells</i>"]

    subgraph boundary["IDLE-AI"]
        direction TB
        webapp["Web Application"]
        runtime["Agent Runtime<br/><i>adopted ZerePy</i>"]
        contracts["Smart Contracts"]
    end

    llm["LLM Providers<br/><i>OpenAI · Anthropic · others</i>"]
    social["Social Platforms<br/><i>X · Farcaster · Discord</i>"]
    chains["EVM Testnets<br/><i>Sepolia · EDU Chain · Sonic</i>"]
    ipfs["IPFS<br/><i>via Pinata</i>"]
    wallet["Wallet<br/><i>via WalletConnect</i>"]

    creator --> webapp
    trader --> webapp

    webapp -->|"signs transactions"| wallet
    webapp -->|"chat and load"| runtime
    webapp -->|"uploads icons"| ipfs
    webapp -->|"reads and writes"| contracts

    runtime -->|"completions"| llm
    runtime -->|"posts and reads"| social

    wallet -->|"broadcasts"| chains
    contracts -.->|"deployed on"| chains
```
````

- [ ] **Step 2: Verify**

```bash
grep -n "chains:" "$IDLE_SRC/Frontend-IDLE/src/config/RainbowkitConfig.tsx"
ls "$IDLE_SRC/AIAgent-IDLE/src/connections/"
```

Expected: the chain list and connector names in the document match this output.

- [ ] **Step 3: Run verification, then commit**

```bash
bash tools/verify-docs.sh
git add docs/01-context.md
git commit -m "docs: add system context (C4 level 1)"
```

---

### Task 3: Containers (`docs/02-containers.md`)

**Files:** Create `docs/02-containers.md`

**Interfaces:**
- Consumes: names from `01-context.md`.
- Produces: deployable names **Web Application**, **Agent Runtime**, **Smart Contracts**.

- [ ] **Step 1: Write the document**

One section per deployable — technology, how it runs, what it talks to:

*Web Application* — Next.js App Router, TypeScript, wagmi with RainbowKit. Runs as a Next.js server. Its three `POST` API routes run server-side.

*Agent Runtime* — Python 3.10 under Poetry, exposing FastAPI via the optional `server` extra (`fastapi`, `uvicorn`). Ships with a `Dockerfile` and `replit.nix`. State is a `ServerState` object holding the loaded agent and a background thread running the agent loop. **State plainly, in this section, that this is ZerePy.**

*Smart Contracts* — Solidity `0.8.28` under Hardhat with TypeScript, deployed across four testnets.

Communication section, one subsection per edge:

- *Web Application → Agent Runtime*: `POST /api/chat` forwards `{ prompt }` to the runtime's `/chat`; `POST /api/agent` calls `/agents/{name}/load`. Both target a hardcoded `ngrok-free.app` hostname committed in the route files. Cross-reference `07-deployment.md`.
- *Web Application → Smart Contracts*: wagmi reads and writes against `FactoryToken`, `IdleToken`, and `Swap`, with the address selected by connected `chainId`.
- *Web Application → Pinata*: `POST /api/pinata` uploads agent icons to IPFS.
- *Agent Runtime → providers*: each connector in `src/connections/` owns one external integration, registered through `connection_manager.py`.

Diagram:

````markdown
```mermaid
flowchart LR
    subgraph client["User's Browser"]
        ui["<b>Web Application</b><br/>Next.js · TypeScript<br/>wagmi · RainbowKit"]
    end

    subgraph server["Next.js server"]
        api["API routes<br/>/api/chat · /api/agent · /api/pinata"]
    end

    subgraph runtime["Agent Runtime host"]
        zerepy["<b>Agent Runtime</b><br/>Python · FastAPI<br/>adopted ZerePy"]
    end

    subgraph chain["EVM testnets"]
        idle["<b>IdleToken</b><br/>IDL"]
        factory["<b>FactoryToken</b><br/>launches agent tokens"]
        swap["<b>Swap</b><br/>IDL / ETH pool"]
    end

    pinata["Pinata<br/>IPFS"]
    providers["LLM and social providers"]

    ui --> api
    ui -->|"JSON-RPC"| idle
    ui -->|"JSON-RPC"| factory
    ui -->|"JSON-RPC"| swap

    api -->|"HTTPS via ngrok tunnel"| zerepy
    api --> pinata
    zerepy --> providers

    factory -->|"deploys ERC20Token"| chain
    factory -->|"IERC20"| idle
```
````

- [ ] **Step 2: Verify, run, commit**

```bash
grep -n "ngrok\|fetch(" "$IDLE_SRC/Frontend-IDLE/src/app/api/chat/route.ts" "$IDLE_SRC/Frontend-IDLE/src/app/api/agent/route.ts"
bash tools/verify-docs.sh
git add docs/02-containers.md && git commit -m "docs: add container view (C4 level 2)"
```

---

### Task 4: Smart contracts (`docs/03-components/smart-contracts.md`)

**Files:** Create `docs/03-components/smart-contracts.md`

**Interfaces:**
- Consumes: **Smart Contracts** from `02-containers.md`.
- Produces: the canonical contract reference used by `04-flows.md`, `05-data-model.md`, `06-security-model.md`.

- [ ] **Step 1: Write the document**

Use the Established Facts sections for `IdleToken`, `ERC20Token`, `FactoryToken`, `Swap`, and `TokenSwap` as authoritative content. For each: purpose, state table, structs as verbatim Solidity, functions with preconditions quoted from their `require` statements, events, access control, and invariants.

Specific points that must appear:

- `FactoryToken` deploys each `ERC20Token` with the factory as owner and holder of the full 1,000,000,000 supply, then transfers `amountOfTokens` to the creator and an equal amount to a hardcoded address. State the address and note it is fixed in bytecode.
- The `IDL` paid in accumulates with no withdrawal function.
- `TokenTsBought` — spelled `TokensBought` — is declared and never emitted.
- `TokenSwap.addPair` is callable by anyone; `addLiquidity` is `onlyOwner`.
- `IdleToken.burn` is `onlyOwner` and burns the caller's own balance.
- Three exchange mechanisms coexist: `Swap` (constant product, `IDL`/ETH), `FactoryToken.swapToken` (constant product over the factory's balances), and `TokenSwap` (fixed rate). Say so explicitly — a reader needs to know which is which.

Testing subsection: four Hardhat test files, no test for `ERC20Token`.

Close with a pointer to `07-deployment.md` for the contracts referenced by the frontend that have no source here.

Lifecycle diagram:

````markdown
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
````

- [ ] **Step 2: Verify, run, commit**

```bash
grep -nE "function |struct |event |constant|transfer\(" "$IDLE_SRC/SmartContract-IDLE/contracts/FactoryToken.sol"
ls "$IDLE_SRC/SmartContract-IDLE/test/"
bash tools/verify-docs.sh
git add docs/03-components/smart-contracts.md && git commit -m "docs: add smart contracts component documentation"
```

---

### Task 5: Agent runtime (`docs/03-components/agent-runtime.md`)

**Files:** Create `docs/03-components/agent-runtime.md`

**Interfaces:**
- Consumes: **Agent Runtime** from `02-containers.md`.
- Produces: the attribution statement that `README.md` and ADR 0001 both reference.

- [ ] **Step 1: Write the document, attribution first**

The document **opens** with a section titled "Provenance" before any description of design. It states that `AIAgent-IDLE` derives from ZerePy, MIT licensed, authored by the Blorm team, and lists the four pieces of evidence: `pyproject.toml` declaring `name = "ZerePy"` with Blorm authors, the README's statement about the Zerebro backend, the `ZerePyServer` class in `src/server/app.py`, and `idle.json` retaining ZerePy's example biography. It says directly that the modular connection architecture is upstream design. Link to ADR 0001.

Then, in order:

*Runtime shape* — Poetry, Python 3.10, optional `server` extra, `Dockerfile`, `replit.nix`.

*The connection system* — described at the level a reader needs: `base_connection.py` defines the abstract interface, `connection_manager.py` registers and dispatches, and twenty-two connectors implement it. Group them in a table by category (LLM, social, chain) using the exact module names from the Established Facts. Note this is upstream design, described here because the system depends on it — not claimed as IDLE's.

*The HTTP surface* — the routes in `src/server/app.py`: root status, `/chat`, list agents, `/agents/{name}/load`, list connections, agent action, start, stop, configure connection, connection status. `ServerState` holds the loaded agent and runs the loop on a background thread.

*What is IDLE's here* — the agent configuration. `idle.json` and `IDLE AI.json` define the platform's own agent: name `IDLE AI`, traits, `loop_delay: 900`, one `openai` config entry with `gpt-4o`, empty `tasks`. State plainly that `idle.json`'s biography still contains ZerePy's example text, and that `tasks` is empty — the agent as configured has no scheduled behaviour.

*How it joins the platform* — the frontend's two API routes are the only link; the runtime has no knowledge of the contracts, and no contract calls the runtime. Cross-reference `06-security-model.md`.

- [ ] **Step 2: Verify, run, commit**

```bash
grep -n "name\|authors" "$IDLE_SRC/AIAgent-IDLE/pyproject.toml" | head -5
grep -n "class ZerePyServer" "$IDLE_SRC/AIAgent-IDLE/src/server/app.py"
ls "$IDLE_SRC/AIAgent-IDLE/src/connections/"
bash tools/verify-docs.sh
git add docs/03-components/agent-runtime.md && git commit -m "docs: add agent runtime component documentation"
```

---

### Task 6: Web application (`docs/03-components/web-app.md`)

**Files:** Create `docs/03-components/web-app.md`

- [ ] **Step 1: Write the document**

Use the frontend Established Facts. Sections: stack and dependencies; the route table verbatim; the three API routes with request and response shapes; chain configuration; contract bindings; components by role; state management.

Chain configuration must be precise: `getDefaultConfig` registers `[sepolia, EDUChainTestnetNetwork, SonicNetwork]`; `projectId` is hardcoded; `src/config/chain.ts` exports Manta, Sonic, and Lisk but is not imported by the active config; Manta and Xellar Kit blocks are present but commented out. Note that `SonicNetwork.nativeCurrency.name` reads `"Manta Pacific Sepolia Testnet"` while its symbol is `"S"`.

Contract bindings: `src/contracts/` holds addresses per network and inlined ABIs, and `/agents/[ca]/page.tsx` selects the address set by `chainId` — quote the `656476` branch as the example.

- [ ] **Step 2: Verify, run, commit**

```bash
find "$IDLE_SRC/Frontend-IDLE/src/app" -name "page.tsx" -o -name "route.ts" | sort
grep -n "chains:\|projectId" "$IDLE_SRC/Frontend-IDLE/src/config/RainbowkitConfig.tsx"
bash tools/verify-docs.sh
git add docs/03-components/web-app.md && git commit -m "docs: add web application component documentation"
```

---

### Task 7: Flows (`docs/04-flows.md`)

**Files:** Create `docs/04-flows.md`

- [ ] **Step 1: Write six flows**

Each: heading, plain-language paragraph, Mermaid `sequenceDiagram`, a short note.

1. **Launching an agent** — the headline flow. Form at `/agents/create`, icon to IPFS via `/api/pinata`, `approve` of `IDL` to the factory, `createTokenWithPayment`, factory deploys `ERC20Token`, allocations to creator and the hardcoded dev address, `TokenCreated`.
2. **Browsing agents** — `/agents` reads `getAllTokens()` from the factory for the connected chain.
3. **Chatting with an agent** — `AgentModal` posts to `/api/agent` to load, then `/api/chat` per message; both traverse the ngrok tunnel to the runtime.
4. **Trading an agent token** — `BuySell` calls `calculateSwap` then `swapToken` on the factory.
5. **Swapping IDL and ETH** — `/swap` against the `Swap` contract, `address(0)` denoting ETH.
6. **Switching network** — `SwitchChain` moves between the three registered chains and the address set changes with `chainId`.

Flow 1 diagram:

````markdown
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
````

Below it, note factually that `amountOfTokens` is `paymentAmount * 100_000`, that an equal amount goes to a fixed address written into the contract, and that the `IDL` received stays in the factory. Point to `06-security-model.md` and `08-future-work.md` items 2 and 3.

- [ ] **Step 2: Verify, run, commit**

```bash
grep -rn "createTokenWithPayment\|getAllTokens\|swapToken" "$IDLE_SRC/Frontend-IDLE/src" | head
bash tools/verify-docs.sh
git add docs/04-flows.md && git commit -m "docs: add end-to-end flow documentation"
```

---

### Task 8: Data model (`docs/05-data-model.md`)

**Files:** Create `docs/05-data-model.md`

- [ ] **Step 1: Write the document**

*On-chain* — `TokenInfo` field by field, noting that agent metadata including `Behavior`, `Twitter`, and `Website` is stored on-chain as strings rather than behind a URI, and that `tokens` is an array while `tokenDetails` is a mapping, so the same record is stored twice. `IdleToken`'s `whitelist` and `_tokenURI`. `Swap`'s per-token balances. `TokenSwap`'s nested `pairs` mapping.

*Off-chain* — the agent JSON schema as it appears in `idle.json`: `name`, `bio`, `traits`, `examples`, `example_accounts`, `loop_delay`, `config`, `tasks`, `use_time_based_weights`, `time_based_multipliers`. Show `idle.json` verbatim; it is short and it is the clearest single artefact of what an IDLE agent is.

*IPFS* — icons uploaded through `/api/pinata`, referenced from `TokenInfo.iconURL`.

*Data residency table* — what lives on-chain, in IPFS, in the runtime's memory, and in provider accounts.

*Relationship between the two halves* — `TokenInfo.Behavior` is stored on-chain per agent, while the runtime reads its personality from JSON files on the runtime host. Nothing connects them automatically. State this plainly; it is the single most important structural fact about how the AI layer and the token layer relate, and it belongs in this document rather than being left implicit.

- [ ] **Step 2: Verify, run, commit**

```bash
cat "$IDLE_SRC/AIAgent-IDLE/agents/idle.json"
bash tools/verify-docs.sh
git add docs/05-data-model.md && git commit -m "docs: add data model documentation"
```

---

### Task 9: Security model (`docs/06-security-model.md`)

**Files:** Create `docs/06-security-model.md`

Descriptive, never evaluative. No words like *insecure*, *vulnerable*, *critical*, *broken*, *exploit*.

- [ ] **Step 1: Write the document**

*How to read this* — this maps trust boundaries; remedies live in `08-future-work.md`.

*Trust zones* — the chain (public, tamper-evident, `require` holds unconditionally); the Next.js server (holds the Pinata credential and the runtime hostname); the agent runtime host (holds LLM and social credentials, runs the loop); the browser (user-controlled); external providers.

*Access control inventory* — a table covering `IdleToken` owner-only functions, `FactoryToken` (creation open to anyone with `IDL`; `Ownable` owner set to deployer), `TokenSwap.addPair` (anyone) versus `addLiquidity` (`onlyOwner`), `Swap` (all functions open).

*Credential custody* — a table of every credential and where it lives: LLM and social keys on the runtime host; Pinata credential server-side; explorer keys committed in `hardhat.config.ts`; an Alchemy key committed in `CardSwap.tsx`; a WalletConnect `projectId` committed in `RainbowkitConfig.tsx`; and the deployer key committed in `deploy.txt`. For the last, state that it is present in the repository and in git history, that the corresponding address has Base mainnet transaction history, and that the credential must therefore be treated as compromised. **Do not reproduce the key.**

*The hardcoded allocation recipient* — state that `createTokenWithPayment` sends a developer allocation to `0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA`, that this is the address whose key is in `deploy.txt`, and that the value is fixed in deployed bytecode. One or two sentences, factual.

*Value custody* — `IDL` paid for creation accumulates in `FactoryToken` with no withdrawal function; pool liquidity in `Swap` is not attributed to providers.

*Boundary between the AI layer and the token layer* — the only link is two Next.js API routes to a tunnel hostname; the contracts neither call nor verify the runtime.

Trust boundary diagram: four subgraphs — browser, Next.js server, runtime host, chain — with the ngrok edge drawn explicitly.

- [ ] **Step 2: Tone and credential check**

```bash
grep -niE '\b(insecure|vulnerab|broken|critical|exploit|attack|flaw|bug|dangerous|severe)\b' docs/06-security-model.md || echo "OK"
grep -il 'b2a4beeb5db5eb35' docs/06-security-model.md && echo "STOP: credential present" || echo "OK: credential absent"
```

Expected: `OK` from both.

- [ ] **Step 3: Run verification, commit**

```bash
bash tools/verify-docs.sh
git add docs/06-security-model.md && git commit -m "docs: add security and trust boundary model"
```

---

### Task 10: Deployment (`docs/07-deployment.md`)

**Files:** Create `docs/07-deployment.md`

- [ ] **Step 1: Write the document**

*Networks* — the six Hardhat networks with chain IDs, and the three the wallet registers. Note the difference: Manta Pacific is configured for deployment and has deployed addresses, but is not registered in the active wallet config.

*Address book* — the full table from the Established Facts, grouped by contract, with a column per network. Every address copied from `tools/known-addresses.txt`.

*Contract build* — `solidity: "0.8.28"`, `vars.get("PRIVATE_KEY")`, the four deploy scripts, the Ignition directory, and the `customChains` verification entries.

*Contracts referenced but not present* — `ABI.ts` exports `BONDING_CURVE_TOKEN_ABI`, `FACTORY_EXCHANGE_ABI`, and addresses `FACTORY_EXCHANGE_ADDRESS` and `AI_INTERACTION_ADDRESS`, with no corresponding source in `contracts/`. State it factually and point at `08-future-work.md` item 5.

*The agent runtime endpoint* — `/api/chat` and `/api/agent` target a hardcoded `ngrok-free.app` hostname. Explain what that implies operationally: free ngrok hostnames change when the tunnel restarts, so the link is not durable. Point at item 4. Do not quote the full hostname; describe it.

*`deploy.txt`* — state that it holds a deployment command carrying credentials, that it targets `src/Scm2.sol:SupplyChainManagement` which does not exist in this repository, and cross-reference `06-security-model.md`. Never reproduce its contents.

*Environment and local development* — the variables each repository needs, and commands: `npx hardhat compile` / `npx hardhat test` for contracts; `poetry install` and the server extra for the runtime; `npm install` / `npm run dev` for the frontend.

- [ ] **Step 2: Verify, run, commit**

```bash
grep -ohE '0x[0-9a-fA-F]{40}' docs/07-deployment.md | tr 'A-F' 'a-f' | sort -u
bash tools/verify-docs.sh
git add docs/07-deployment.md && git commit -m "docs: add deployment documentation"
```

Expected: verification check 5 passes, so every address is whitelisted.

---

### Task 11: Future work (`docs/08-future-work.md`)

**Files:** Create `docs/08-future-work.md`

**Interfaces:** The ten items are numbered exactly as in the Established Facts "Findings to document" list. Earlier documents cross-reference these numbers; the numbering is fixed.

- [ ] **Step 1: Write the document**

Opening: IDLE-AI is a working platform with a clear next stage; items are ordered by leverage.

Each item gets two to four paragraphs — what exists today, what the change is, what it unlocks — framed as the next step, never as a repair. Item 1 (rotate the deployer credential) and item 2 (redeploy the factory without the hardcoded recipient) should be stated as sequential: rotating alone does not change the deployed bytecode, so the factory redeployment is what actually closes it.

Close with a short paragraph on relationships: items 1 and 2 are prerequisites for anything value-bearing; items 4 and 5 are what turn the platform from a demonstration into a service; item 10 is what makes all the rest routine.

- [ ] **Step 2: Tone check, numbering check, commit**

```bash
grep -niE '\b(bug|broken|flaw|vulnerab|insecure|wrong|mistake|critical)\b' docs/08-future-work.md || echo "OK"
grep -nE '^## [0-9]+\.' docs/08-future-work.md
bash tools/verify-docs.sh
git add docs/08-future-work.md && git commit -m "docs: add future work roadmap"
```

Expected: no tone hits; ten numbered sections.

---

### Task 12: Decision records 0001–0005

**Files:** Create `docs/adr/0001-adopt-zerepy-runtime.md`, `0002-token-per-agent-factory.md`, `0003-pay-in-platform-token.md`, `0004-fixed-supply-per-token.md`, `0005-on-chain-agent-metadata.md`

Every record uses this template:

```markdown
# NNNN. <Title>

**Status:** Accepted
**Date:** <month visible in the repository history>

## Context

<Forces in play.>

## Decision

<What was chosen.>

## Consequences

<What it bought, what it cost, what follows.>
```

- [ ] **Step 1: Write all five**

**0001 — Adopt ZerePy as the agent runtime.** Context: the platform needed agents that could talk to many LLMs and post to social platforms; building that connector surface is months of work and is not what makes a launchpad distinctive. Decision: adopt ZerePy (MIT, Blorm) largely as-is, keeping its connection architecture, CLI, and FastAPI server, and supply IDLE's own agent configuration. Consequences: roughly twenty integrations arrived at once, and the platform's effort concentrated on the token layer and interface, which is where its own design lives. The costs are that the runtime's architecture is upstream's to change, that no record exists of which revision was forked (`08-future-work.md` item 9), and that residual upstream identifiers remain visible — `pyproject.toml` still names the package `ZerePy` and `idle.json` still carries ZerePy's example biography. Attribution is therefore a documentation obligation, discharged in `../03-components/agent-runtime.md`.

**0002 — One ERC-20 per agent, deployed by an on-chain factory.** Context: an agent needs an asset for people to hold and trade; the alternatives were one shared token with internal accounting, or off-chain balances. Decision: `FactoryToken.createTokenWithPayment` deploys a fresh `ERC20Token` per agent and records a `TokenInfo`. Consequences: each agent's token is a real ERC-20 that any wallet or explorer understands, and the factory is a single discoverable registry via `getAllTokens()`. The costs are a deployment's gas per launch, and a factory that holds every token's full supply and therefore every token's liquidity.

**0003 — Charge for agent creation in the platform token.** Context: creation had to cost something to deter spam, and the platform token needed a reason to be held. Decision: `createTokenWithPayment` takes `_paymentAmount` in `IDL`, checking allowance and balance before `transferFrom`. Consequences: `IDL` acquires a concrete use, and the creation price is denominated in the platform's own unit. The costs are a two-transaction flow — approve, then create — and payment accumulating in the factory with no withdrawal path (`../08-future-work.md` item 3). The allocation formula ties the two together: `amountOfTokens = _paymentAmount * 100_000`, so paying more mints the creator more of their own token.

**0004 — Fixed 1,000,000,000 supply for every launched token.** Context: per-launch supply choices invite confusion when comparing agents. Decision: `FIXED_TOTAL_SUPPLY = 1_000_000_000 * 10 ** 18`, minted to the factory at deployment. Consequences: every agent token is directly comparable, and supply cannot be inflated after launch since `ERC20Token` has no mint path beyond construction. The cost is that the circulating fraction depends entirely on how much was paid at creation, so two agents with the same nominal supply can have very different float.

**0005 — Store agent metadata on-chain in the factory.** Context: the interface needs each agent's name, icon, description, links, and behaviour, and those had to live somewhere discoverable. Decision: `TokenInfo` carries `name`, `ticker`, `iconURL`, `description`, `Twitter`, `Website`, `Behavior`, `createdAt`, `owner`, `totalSupply`, and `tokenAddress` on-chain, with only the icon on IPFS. Consequences: the whole catalogue is readable from one `getAllTokens()` call with no indexer or database, which is why the platform has three deployables rather than four. The costs are storage gas proportional to the text supplied, metadata that cannot be corrected after creation, and the same record written twice — into the `tokens` array and the `tokenDetails` mapping.

- [ ] **Step 2: Verify names match the index, run, commit**

```bash
grep -oE '\(00[0-9]{2}-[a-z-]+\.md\)' docs/adr/README.md | tr -d '()' | sort > .verify/indexed.txt
ls docs/adr/*.md | xargs -n1 basename | grep -v '^README' | sort > .verify/actual.txt
comm -23 .verify/indexed.txt .verify/actual.txt
bash tools/verify-docs.sh
git add docs/adr/000[1-5]-*.md && git commit -m "docs: add decision records 0001-0005"
```

Expected: five remaining entries, all from Task 13.

---

### Task 13: Decision records 0006–0010

**Files:** Create `docs/adr/0006-four-testnet-deployment.md`, `0007-hardhat-typescript.md`, `0008-rainbowkit-wallet-layer.md`, `0009-api-routes-as-agent-bridge.md`, `0010-three-repositories.md`

Use the identical template from Task 12, repeated here so this task stands alone:

```markdown
# NNNN. <Title>

**Status:** Accepted
**Date:** <month visible in the repository history>

## Context

<Forces in play.>

## Decision

<What was chosen.>

## Consequences

<What it bought, what it cost, what follows.>
```

- [ ] **Step 1: Write all five**

**0006 — Deploy across four testnets rather than committing to one.** Context: the platform was built during a period of active ecosystem programmes, and each chain reached a different audience. Decision: Hardhat configures `mantaPacificTestnet`, `sonicTestnet`, `sepolia`, and `opencampus`, with a deployed address set per network recorded in the frontend. Consequences: the platform can be demonstrated wherever its audience is, and the contracts proved portable across four EVM chains without modification. The costs are four address sets to keep aligned by hand, liquidity split across chains, and drift between what is deployed and what the wallet registers — Manta Pacific has addresses but is not among the three chains `getDefaultConfig` registers.

**0007 — Hardhat with TypeScript as the contract toolchain.** Context: the contracts needed compiling, testing, deployment scripting, and verification across four chains with custom explorers. Decision: Hardhat with `@nomicfoundation/hardhat-toolbox`, Solidity `0.8.28`, tests and scripts in TypeScript, `customChains` entries for each explorer, and `vars.get("PRIVATE_KEY")` for the deployer. Consequences: tests share a language and type system with the frontend, so contract shapes are familiar across repositories, and `customChains` made verification work on chains without first-party support. The costs are tests written against an ABI rather than in Solidity, and a configuration file that grew a hardcoded explorer key per network (`../08-future-work.md` item 6).

**0008 — RainbowKit as the wallet layer.** Context: users arrive with different wallets across four testnets, several of which wallets do not know natively. Decision: `getDefaultConfig` from RainbowKit with `ssr: true`, custom `Chain` definitions for EDU Chain and Sonic, and a `SwitchChain` component with faucet links. Consequences: chain switching and wallet choice came with the library, and defining chains in code let unsupported networks appear as first-class options. The costs are a `projectId` committed in source, and chain definitions maintained in two places — `RainbowkitConfig.tsx` for the active set and `src/config/chain.ts` for a set no longer imported.

**0009 — Server-side API routes as the bridge to the agent runtime.** Context: the runtime is a Python service on a different host, and the browser needed to reach it without the runtime being exposed directly to every visitor. Decision: two Next.js route handlers, `/api/chat` and `/api/agent`, forward to the runtime and return only the fields the interface uses — `data.response` and `data.status`. Consequences: the runtime's address and shape stay server-side, the browser talks only to its own origin, and the response surface is deliberately narrow. The costs are that the runtime's hostname is a committed constant rather than configuration, and that the current value is a free-tier tunnel whose hostname does not survive a restart (`../08-future-work.md` item 4).

**0010 — Three separate repositories rather than a monorepo.** Context: three deployables with three unrelated toolchains — Poetry and Python, Hardhat and TypeScript, Next.js and npm — and one of them adopted wholesale from upstream. Decision: one repository each. Consequences: each stays small with an uncomplicated toolchain, and keeping the adopted runtime in its own repository preserves a clean seam against upstream, which matters for tracking ZerePy later. The costs are that ABIs and addresses are duplicated by hand into the frontend, with no shared source of truth, and that the contracts referenced in `ABI.ts` without source in `contracts/` went unnoticed as a result (`../08-future-work.md` item 5).

- [ ] **Step 2: Verify and commit**

```bash
ls docs/adr/*.md | xargs -n1 basename | grep -v '^README' | sort
for f in docs/adr/00*.md; do printf '%s: %s words\n' "$f" "$(wc -w < $f)"; done
bash tools/verify-docs.sh
git add docs/adr/000[6-9]-*.md docs/adr/0010-*.md && git commit -m "docs: add decision records 0006-0010"
```

Expected: ten files, each at least 150 words, and **all six checks pass, exit 0**.

---

### Task 14: Front door (`README.md`)

**Files:** Create `README.md`

Written last so every link resolves and every claim is already supported.

- [ ] **Step 1: Write the README**

900–1500 words plus diagrams. Structure:

- Title and one-line description: IDLE-AI is a launchpad where anyone can create an AI agent and give it a tradable token.
- **The problem** — two paragraphs. Launching an AI agent that people can actually own a piece of requires three unrelated things at once: a runtime that can drive the agent, contracts that mint and trade its token, and an interface that makes both approachable. Most projects solve one and stub the others.
- **How it works** — four or five sentences, no jargon: describe the agent, pay in the platform token, receive a token minted for it, trade it, and chat with the agent itself.
- **System at a glance** — the context diagram from `docs/01-context.md`, reproduced.
- **The three components** — one paragraph each, linking to its document. The agent runtime paragraph **states the ZerePy provenance in its first sentence**.
- **The headline flow** — the launch sequence diagram from `docs/04-flows.md`, reproduced.
- **Design decisions** — four or five sentences linking to ADRs 0001, 0002, 0003, and 0005.
- **Where this is heading** — three or four sentences summarising `docs/08-future-work.md`, leading with the credential rotation and factory redeployment.
- **Documentation map** — a table of every document and the question it answers.
- **Source repositories** — the three GitHub URLs with one-line roles.
- **About this repository** — documents the system as built, contains no application code, and every identifier is quoted verbatim; `tools/verify-docs.sh` enforces the structural guarantees.

- [ ] **Step 2: Verify and commit**

```bash
bash tools/verify-docs.sh
grep -c '```mermaid' README.md
wc -w README.md
grep -ci "zerepy" README.md
git add README.md && git commit -m "docs: add repository front door"
```

Expected: all six checks pass; at least 2 mermaid blocks; 900–1600 words; ZerePy mentioned at least once.

---

### Task 15: Final consistency pass

- [ ] **Step 1: Full verification**

```bash
bash tools/verify-docs.sh
```

Expected: all six checks pass, exit 0.

- [ ] **Step 2: Contract identifiers exist in source**

```bash
for id in IdleToken ERC20Token FactoryToken TokenSwap Swap createTokenWithPayment \
          getAllTokens getTokenByAddress getTokenByIndex calculateSwap swapToken \
          addLiquidity removeLiquidity addPair claimToken addToWhitelist \
          removeFromWhitelist setTokenURI tokenDetails FIXED_TOTAL_SUPPLY; do
  grep -rq "$id" "$IDLE_SRC/SmartContract-IDLE/contracts/" || echo "NOT IN SOURCE: $id"
done
```

Expected: no output.

- [ ] **Step 3: No invented identifiers**

```bash
grep -rhoE '`[a-zA-Z_][a-zA-Z0-9_]{3,}`' docs/ README.md --exclude-dir=superpowers \
  | tr -d '`' | sort -u > .verify/documented-ids.txt
: > .verify/unverified-ids.txt
while IFS= read -r id; do
  grep -rq --exclude-dir=node_modules --exclude-dir=.git "$id" "$IDLE_SRC" \
    || echo "$id" >> .verify/unverified-ids.txt
done < .verify/documented-ids.txt
cat .verify/unverified-ids.txt
```

Expected: only ordinary prose words and this documentation's own vocabulary. Review each line; anything that reads like a code identifier and is not in the source must be corrected.

- [ ] **Step 4: Tone sweep**

```bash
grep -rniE '\b(insecure|vulnerab|exploit|broken|flaw|dangerous|severe|critical|mistake)\b' \
  docs/ README.md --exclude-dir=superpowers
```

Expected: no output.

- [ ] **Step 5: Credential guard**

```bash
grep -ril 'b2a4beeb5db5eb35' docs/ README.md tools/ && echo "STOP" || echo "OK: credential absent"
grep -rn "ngrok-free.app" docs/ README.md | grep -v "ngrok-free.app\`\|hostname" || echo "OK: hostname described, not quoted"
```

Expected: `OK` from the first. For the second, confirm by eye that no full tunnel hostname is reproduced.

- [ ] **Step 6: Source repositories unmodified**

```bash
for r in AIAgent-IDLE SmartContract-IDLE Frontend-IDLE; do
  printf '%s: ' "$r"; git -C "$IDLE_SRC/$r" status --porcelain | head -1 || true; echo "clean-if-blank"
done
```

Expected: no changed files in any repository.

- [ ] **Step 7: Render every diagram**

Extract each ` ```mermaid ` block to a `.mmd` file and render it:

```bash
npx -y @mermaid-js/mermaid-cli@11 -i diagram.mmd -o diagram.svg
```

Expected: every diagram renders without error. A diagram that fails to parse shows as an error block on GitHub.

- [ ] **Step 8: Commit corrections and stop**

```bash
git add -A
git commit -m "docs: final consistency and accuracy pass"
```

Do **not** create a remote or push. Report that the set is complete and verified, and that publication is the owner's decision. If publication is approved, the repository name matching the organisation's convention is `Architecture-IDLE`.

---

## Self-Review

**Spec coverage.** Every spec section maps to a task: structure and tooling → Task 1; the eight numbered documents → Tasks 2–11; ten ADRs → Tasks 12–13; README → Task 14; conventions, success criteria, and the no-modification constraint → Global Constraints plus Task 15. The spec's ZerePy attribution requirement appears as a global constraint, as the opening section of Task 5, as ADR 0001, and as a README requirement checked mechanically in Task 14. The spec's credential boundary appears as a global constraint, as verification check 6 written in Task 1, and as explicit steps in Tasks 9 and 15.

**Placeholder scan.** No `TBD`, no "implement later". Task 13 repeats the ADR template rather than referring back to Task 12. Every diagram is complete Mermaid source; every verification step gives the command and the expected result.

**Type consistency.** Deployable names (**Web Application**, **Agent Runtime**, **Smart Contracts**) are fixed in Task 3 and used unchanged through Task 14. ADR filenames are fixed in Task 1's index and matched in Tasks 12–13, checked mechanically in Task 12 Step 2. Future-work item numbers are fixed by the Established Facts list, used by Tasks 4, 5, 6, 9, 10, 12, and 13, and confirmed in Task 11. The address whitelist written in Task 1 is what Task 10 must draw from, enforced by check 5.
