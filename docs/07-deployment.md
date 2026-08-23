# 7. Deployment

Three deployables, four testnets, and one address book that has to stay aligned
by hand. This document records where everything runs, which addresses are live
on which chain, how the contracts are built and verified, and what a local
development environment needs.

## Networks

`SmartContract-IDLE/hardhat.config.ts` compiles with `solidity: "0.8.28"` and
configures six networks:

| Hardhat network | Chain ID | RPC | Deployment target |
|---|---|---|---|
| `localhost` | `31337` | `http://127.0.0.1:8545` | local node |
| `hardhat` | `31337` | in-process | test runs |
| `mantaPacificTestnet` | `3441006` | `https://pacific-rpc.sepolia-testnet.manta.network/http` | yes |
| `sonicTestnet` | `57054` | `https://rpc.blaze.soniclabs.com` | yes |
| `sepolia` | `11155111` | `https://sepolia.drpc.org` | yes |
| `opencampus` | `656476` | `https://rpc.open-campus-codex.gelato.digital/` | yes |

Each of the four public networks takes `accounts: [PRIVATE_KEY]`, where
`PRIVATE_KEY` is read at the top of the file with Hardhat's
`vars.get("PRIVATE_KEY")` — a value from Hardhat's own encrypted variable store
rather than from a `.env` file or the source.

The wallet layer registers three of these four. `RainbowkitConfig.tsx` passes
`chains: [sepolia, EDUChainTestnetNetwork, SonicNetwork]` — chain IDs
`11155111`, `656476`, and `57054`. **Manta Pacific is configured for deployment
and has deployed addresses recorded in the frontend, but is not among the chains
the wallet registers**, so there is no route to those deployments through the
interface. `opencampus` and `EDUChainTestnetNetwork` are the same chain,
`656476`, named differently in the two repositories.

## Address book

Every address below is copied from `Frontend-IDLE/src/contracts/`, and every one
appears in [`../tools/known-addresses.txt`](../tools/known-addresses.txt), which
verification check 5 enforces as the only permitted set.

### `IdleToken` — `Token.ts`

| Export | Network | Address |
|---|---|---|
| `TokenAddress` | Sepolia | `0xbE2097440Fb3bCbbF529b53DaC993B6F22CB09f6` |
| `TokenAddressManta` | Manta Pacific | `0xdBFFbFE94E21Ab4ff2397f4425511f6e1908625D` |
| `TokenAddressSonic` | Sonic | `0x1CA16cb7E040b4a2c1BA7B44bc508776e348EF9d` |
| `TokenAddressEduChainTestnet` | EDU Chain | `0x1CA16cb7E040b4a2c1BA7B44bc508776e348EF9d` |

The last two exports currently hold the same value.

### `FactoryToken` — `FactoryToken.ts`

| Export | Network | Address |
|---|---|---|
| `FactoryTokenAddress` | Sepolia | `0xC6Ed35c1577029d7888259CC3FFAA13071156537` |
| `FactoryTokenAddressManta` | Manta Pacific | `0x1EeD30A26C683e747e9661D71614bd1db5aD2111` |
| `FactoryTokenAddressSonic` | Sonic | `0x05b9D08a2EBE670B506c667886e338187F7e1efa` |
| `FactoryTokenAddressEDUChainTestnet` | EDU Chain | `0x608a23Fab08dE9f305A574C5b7C9E8BD694709e4` |

These four are the ones `/agents/[ca]` selects between by `chainId`. Manta has
an address but no branch.

### `Swap` — `Swap.ts`

| Export | Network | Address |
|---|---|---|
| `swapAddress` | Sepolia | `0x9d2de8DD1ef4fc2917a8d4D110eA6042Fc09f3b4` |
| `swapAddressSonic` | Sonic | `0x09c9078bA0d857c393f532FA67d442E7E92eF356` |
| `swapAddressEDUChainTestnet` | EDU Chain | `0x6f672cDCb715bdE68AEEE704EFBBD6fD734e40eB` |

No Manta entry exists for `Swap`, so coverage differs by contract as well as by
chain.

### `ABI.ts`

| Export | Address |
|---|---|
| `IDLE_TOKEN_ADDRESS` | `0xC448a7c8bF21A30B3ff292462a6526fE59d831cB` |
| `FACTORY_EXCHANGE_ADDRESS` | `0x116Aac1D95f32D699ABaf48a781BE83b8c4F8b43` |
| `AI_INTERACTION_ADDRESS` | `0x10a136A17F28bcF1e532dC19e592728E4571a655` |

These are a separate set from the three files above — `IDLE_TOKEN_ADDRESS` is
not any of the `Token.ts` addresses — with no network annotation in the source.

### Fixed in bytecode

`0xB53F9688e99D34EF93392F88fD01d6E5651d8CfA` is the developer allocation
recipient written as a literal in `FactoryToken.createTokenWithPayment`. It is
not an address book entry that can be edited; it is compiled into all four
deployed factories. See [`06-security-model.md`](06-security-model.md).

### `TokenSwap`

`TokenSwap` has a contract, a deploy script, and a test file, but no address
recorded anywhere in the frontend. It is built and tested but not wired into the
interface.

## Contract build and verification

`@nomicfoundation/hardhat-toolbox` under Hardhat with TypeScript; see
[ADR 0007](adr/0007-hardhat-typescript.md).

Deploy scripts, one per contract, in `scripts/`:

- `deploy_IdleToken.ts`
- `deploy_FactoryToken.ts`
- `deploy_Swap.ts`
- `deploy_TokenSwap.ts`

An `ignition/modules/` directory is also present, containing the Hardhat
Ignition sample module. Deployment in practice runs through the scripts above.

Verification is configured for all four public networks. The `etherscan` block
carries an `apiKey` entry per network and a `customChains` entry giving each
one's explorer API and browser URLs:

| Network | API | Browser |
|---|---|---|
| `mantaPacificTestnet` | `https://pacific-explorer.sepolia-testnet.manta.network/api` | `https://pacific-explorer.sepolia-testnet.manta.network` |
| `sonicTestnet` | `https://api-testnet.sonicscan.org/api` | `https://testnet.sonicscan.org` |
| `sepolia` | `https://api-sepolia.etherscan.io/api` | `https://sepolia.etherscan.io` |
| `opencampus` | `https://edu-chain-testnet.blockscout.com/api` | `https://edu-chain-testnet.blockscout.com` |

The `customChains` entries are what make verification work on chains Hardhat has
no first-party support for. The `apiKey` values are literals in the file: real
keys for `sonicTestnet` and `sepolia`, the string `"any"` for
`mantaPacificTestnet`, and a placeholder for `opencampus`. They are in the
repository and in its history —
[`08-future-work.md`](08-future-work.md) item 6.

## Contracts referenced but not present

`Frontend-IDLE/src/contracts/ABI.ts` exports `BONDING_CURVE_TOKEN_ABI`,
`FACTORY_EXCHANGE_ABI`, `AI_INTERACTION_ABI`, and `ERC20_ABI`, along with
`FACTORY_EXCHANGE_ADDRESS` and `AI_INTERACTION_ADDRESS`.

`SmartContract-IDLE/contracts/` contains five contracts — `IdleToken`,
`ERC20Token`, `FactoryToken`, `Swap`, and `TokenSwap`. There is no bonding-curve
token, no factory exchange, and no AI interaction contract anywhere in it.

The frontend therefore carries interfaces and addresses for three contracts
whose source is not in the contract repository. Whether those deployments exist
on-chain cannot be determined from the repositories alone. This is a direct
consequence of the repository split —
[ADR 0010](adr/0010-three-repositories.md) — and is
[`08-future-work.md`](08-future-work.md) item 5.

## The Agent Runtime endpoint

`/api/chat` and `/api/agent` both build their URL from a hardcoded
`ngrok-free.app` tunnel hostname, written as a string literal in each route
file. It is not read from an environment variable, and the same value is
duplicated across the two files.

Free ngrok tunnels are assigned a fresh hostname each time the tunnel starts.
The consequence is operational and concrete: whenever the runtime host restarts
its tunnel, the committed hostname no longer resolves to it, both routes begin
returning their `500 { error: "Failed to generate response" }` response, and
restoring service requires editing two source files and redeploying the
frontend. The link between the web application and the runtime is therefore as
durable as one tunnel session. This is
[`08-future-work.md`](08-future-work.md) item 4, and the design that put the
hostname there is [ADR 0009](adr/0009-api-routes-as-agent-bridge.md).

## `deploy.txt`

`SmartContract-IDLE/deploy.txt` sits at the repository root and holds a single
`forge create` invocation carrying a deployer private key, an Alchemy RPC key,
and an Etherscan API key inline. It was committed in `559ce36`.

The command targets `src/Scm2.sol:SupplyChainManagement`. No such contract, and
no `src/` directory, exists in this repository — it belongs to unrelated work.
The file is not part of IDLE-AI's deployment process; the four scripts in
`scripts/` are.

**Its contents are not reproduced anywhere in this documentation**, and
`tools/verify-docs.sh` check 6 fails the build if the key appears. The custody
consequences are set out in [`06-security-model.md`](06-security-model.md), and
the sequence that resolves them is
[`08-future-work.md`](08-future-work.md) items 1 and 2.

## Environment and local development

### `SmartContract-IDLE`

`PRIVATE_KEY` through Hardhat's variable store:

```bash
npx hardhat vars set PRIVATE_KEY
npx hardhat compile
npx hardhat test
npx hardhat run scripts/deploy_IdleToken.ts --network sepolia
```

### `AIAgent-IDLE`

Credentials come from the environment; `.env.example` lists what the connectors
read — among them `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GROQ_API_KEY`,
`ALLORA_API_KEY`, `HYPERBOLIC_API_KEY`, `GALADRIEL_API_KEY`, the `EternalAI`
pair, the six `TWITTER_` values, `FARCASTER_MNEMONIC`, `EVM_PRIVATE_KEY`,
`SOLANA_PRIVATE_KEY`, `SONIC_PRIVATE_KEY`, and `GOAT_RPC_PROVIDER_URL`. Only the
connections an agent's `config` names need to be populated.

```bash
poetry install --extras server
poetry run python main.py
```

The `server` extra resolves to `fastapi`, `uvicorn`, and `requests`. Without it
the runtime still runs as a CLI, but the HTTP surface the web application calls
is unavailable. A `Dockerfile` and a `replit.nix` are provided for containerised
and hosted development respectively.

### `Frontend-IDLE`

Two variables: `PINATA_JWT` (server-side, read by `PinataConfig.ts`) and
`NEXT_PUBLIC_PINATA_GATEWAY_URL`. Contract addresses, the WalletConnect
`projectId`, and the runtime hostname are all in source rather than environment.

```bash
npm install
npm run dev
```

`npm run dev` runs `next dev --turbopack`; `npm run build` and `npm start`
produce and serve a production build.

## Next

- [`08-future-work.md`](08-future-work.md) — where this is heading.
