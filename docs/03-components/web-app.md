# Web Application

The Web Application is where the two halves of IDLE-AI meet. It is the only
component that talks to both the contracts and the Agent Runtime, and the only
one a user ever addresses directly. Everything the platform does — launching an
agent, browsing the catalogue, trading a token, holding a conversation — is
initiated here.

Source: `Frontend-IDLE`.

## Stack

A Next.js application on the App Router, written in TypeScript, styled with
Tailwind. Scripts are `next dev --turbopack` for development, `next build`, and
`next start`.

| Concern | Libraries |
|---|---|
| Chain access | `wagmi`, `viem` |
| Wallet | `@rainbow-me/rainbowkit`, `@xellar/kit` |
| Async state | `@tanstack/react-query` |
| Forms | `formik`, `yup` |
| IPFS | `pinata-web3` |
| Charts | `chart.js`, `recharts`, `lightweight-charts` |
| Motion | `framer-motion`, `motion` |
| Interface primitives | Radix UI (`avatar`, `dialog`, `dropdown-menu`, `label`, `progress`, `scroll-area`, `select`, `slot`, `tabs`), `lucide-react`, `@tabler/icons-react`, `sonner`, `next-themes` |
| Other | `ollama`, `moment`, `react-dropzone`, `clsx`, `tailwind-merge`, `class-variance-authority` |

Two entries are worth noting. `@xellar/kit` is installed but its configuration
is commented out — RainbowKit is the active wallet layer. And `ollama` is a
frontend dependency even though the runtime holds its own Ollama connector.

## Routes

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

The dynamic segment `[ca]` is a contract address: an agent is identified
throughout the interface by the address of its ERC-20, which is also the key
into `FactoryToken.tokenDetails`. `[address]` on the profile route is a wallet
address.

## API routes

Three server-side handlers, all `POST`. They exist so that the browser never
holds a credential and never learns the runtime's address.

### `POST /api/chat`

Accepts `{ message }`. Forwards `{ prompt: message }` as JSON to the runtime's
`/chat` endpoint. On success returns `{ content: data.response }`; on any thrown
error returns `500 { error: "Failed to generate response" }`.

### `POST /api/agent`

Accepts `{ agent }`. Calls the runtime's `/agents/${agent}/load` with `POST`. On
success returns `{ content: data.status }`; on failure the same
`500 { error: "Failed to generate response" }`.

Both handlers build their URL from a hardcoded `ngrok-free.app` tunnel hostname
written as a string literal in the route file, rather than reading it from an
environment variable. The operational consequence is described in
[`../07-deployment.md`](../07-deployment.md); the bridge design is
[ADR 0009](../adr/0009-api-routes-as-agent-bridge.md).

### `POST /api/pinata`

Accepts `multipart/form-data` and reads the `file` field. Uploads it through
`pinata.upload.file(file)` and returns the gateway URL, constructed as
`https://gateway.pinata.cloud/ipfs/${uploadData.IpfsHash}` — a comment in the
source records that `pinata.gateways.convert()` returned `undefined`, which is
why the URL is assembled by hand. Failures return
`500 { error: "Internal Server Error" }`.

The Pinata client is configured in `src/config/PinataConfig.ts` from
`process.env.PINATA_JWT` and `process.env.NEXT_PUBLIC_PINATA_GATEWAY_URL`. The
JWT is server-only, which is the reason this route exists rather than the
browser uploading directly.

## Chain configuration

`src/config/RainbowkitConfig.tsx` is the active configuration. It calls
RainbowKit's `getDefaultConfig` with `appName: "IDLE"`, a `projectId` written
directly into the source, `ssr: true`, and:

```ts
chains: [sepolia, EDUChainTestnetNetwork, SonicNetwork],
```

`sepolia` is imported from `viem/chains`. The other two are declared in the same
file as `satisfies Chain`:

| Constant | `id` | `name` | `nativeCurrency.name` | Symbol |
|---|---|---|---|---|
| `EDUChainTestnetNetwork` | `656476` | `EDU Chain Testnet` | `EDU Chain Testnet` | `EDU` |
| `SonicNetwork` | `57054` | `Sonic Blaze Testnet` | `Manta Pacific Sepolia Testnet` | `S` |

`SonicNetwork.nativeCurrency.name` reads `"Manta Pacific Sepolia Testnet"` while
its `symbol` is `"S"` and its RPC is `https://rpc.blaze.soniclabs.com` — the
name field carries a value left over from the Manta definition directly above
it, which is commented out. Only the name string is affected; the chain id,
symbol, and endpoint are Sonic's.

Two further blocks in this file are present but inactive: the
`MantaPacificNetwork` declaration, and a Xellar Kit configuration with its own
`appName` and chain list. Both are commented out.

There is also a **second** set of chain definitions. `src/config/chain.ts`
exports `MantaPacificNetwork` (`3441006`), `SonicNetwork` (`57054`), and
`LiskNetwork` (`4202`), and the active wallet configuration does not import from
it — the import line is commented out. Chain definitions therefore exist in two
places, of which one is live. This is a consequence noted in
[ADR 0008](../adr/0008-rainbowkit-wallet-layer.md).

## Contract bindings

`src/contracts/` holds four files, each pairing addresses with an inlined ABI:

| File | Exports |
|---|---|
| `Token.ts` | `TokenAddress`, `TokenAddressManta`, `TokenAddressSonic`, `TokenAddressEduChainTestnet`, `TokenABI` |
| `FactoryToken.ts` | `FactoryTokenAddress`, `FactoryTokenAddressManta`, `FactoryTokenAddressSonic`, `FactoryTokenAddressEDUChainTestnet`, and the factory ABI |
| `Swap.ts` | `swapAddress`, `swapAddressSonic`, `swapAddressEDUChainTestnet`, and the swap ABI |
| `ABI.ts` | `IDLE_TOKEN_ADDRESS`, `FACTORY_EXCHANGE_ADDRESS`, `AI_INTERACTION_ADDRESS`, `IDLE_TOKEN_ABI`, `BONDING_CURVE_TOKEN_ABI`, `FACTORY_EXCHANGE_ABI`, `ERC20_ABI`, `AI_INTERACTION_ABI` |

ABIs are pasted in as literals rather than imported from Hardhat artifacts, so
they are a manual copy of the compiled contract shape — a consequence of the
repository split recorded in [ADR 0010](../adr/0010-three-repositories.md).
`TokenAddressEduChainTestnet` currently holds the same value as
`TokenAddressSonic`. The exports in `ABI.ts` name contracts — a bonding-curve
token, a factory exchange, an AI interaction contract — that have no source in
`SmartContract-IDLE/contracts/`; see [`../07-deployment.md`](../07-deployment.md).

### Selecting an address by chain

Pages that read the chain resolve their address set from the connected
`chainId`. `src/app/agents/[ca]/page.tsx` takes `chainId` from wagmi's
`useAccount()` and sets the factory address in an effect keyed on it:

```tsx
} else if (chainId === 656476) {
  setFactoryTokenContract(FactoryTokenAddressEDUChainTestnet);
}
```

with equivalent branches for `11155111` (Sepolia) and `57054` (Sonic). The page
then reads `getTokenByAddress` from whichever factory that resolved to. Manta
Pacific has deployed addresses exported from `src/contracts/`, but no branch
here and no entry in the wallet's chain list.

## Components by role

| Role | Components |
|---|---|
| Launching | `CreateForm` |
| Catalogue and detail | `AgentsCard`, `AgentModal`, `Explore3DCard` |
| Trading | `BuySell`, `BondingProggress`, `TokenChart`, `ChartDummy`, `CardSwap` |
| Chain and wallet | `SwitchChain`, `NetworkTest`, `WalletButton` |
| Distribution | `Airdrop` |
| Landing and narrative | `Hero`, `Hero2`, `Hero3`, `ElizaParallax`, `MeteorMock`, `HookTypewriter`, `Roadmap` |
| Layout | `Header`, `Footer`, `DivBorder`, plus `ui/` and `magicui/` primitives |

`CreateForm` drives the launch flow: it collects the agent's description, posts
the icon to `/api/pinata`, then issues the `approve` and
`createTokenWithPayment` transactions. `AgentModal` drives the conversation,
calling `/api/agent` to load and `/api/chat` per message. `BuySell` calls
`calculateSwap` and `swapToken` on the factory. `CardSwap` fetches a price from
the Alchemy prices API with the key embedded in the request path.

## State management

There is no global store. State is layered instead:

- **Chain state** — wagmi hooks (`useAccount`, `useReadContract`,
  `useWriteContract`), with `@tanstack/react-query` underneath handling caching
  and refetching. The chain is the source of truth, so most "application state"
  is simply a contract read.
- **Form state** — `formik` with `yup` validation, local to the form.
- **Component state** — React `useState` and `useEffect`, including the
  `chainId` effect that resolves contract addresses.
- **Conversation state** — held in the chat component for the session only.
  Nothing is persisted client-side, and the runtime keeps no per-user history.

## Next

- [`../04-flows.md`](../04-flows.md) — these components in sequence.
- [`smart-contracts.md`](smart-contracts.md) — what the bindings above call.
