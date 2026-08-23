# 0008. RainbowKit as the wallet layer

**Status:** Accepted
**Date:** 2025-04

## Context

Users arrive with whichever wallet they already have, and the platform runs on
four testnets — three of which most wallets do not know about natively. A user
on EDU Chain or Sonic Blaze does not have those networks configured, so before
they can do anything the application has to be able to offer the network, hand
the wallet its chain ID, RPC URL, and native currency, and prompt a switch.

Building that is unglamorous and easy to get subtly wrong: connector discovery,
connection state across reloads, the switch-chain prompt, the rejection cases,
and a modal that works on mobile as well as desktop.

RainbowKit provides all of it over wagmi, which the application needs regardless
for contract reads and writes, and its `Chain` type accepts arbitrary network
definitions — so an unregistered testnet can be declared in code and presented
to the user as a first-class option rather than as something they must add by
hand.

## Decision

RainbowKit over wagmi as the wallet layer, configured through `getDefaultConfig`
in `src/config/RainbowkitConfig.tsx`:

```ts
getDefaultConfig({
  appName: "IDLE",
  projectId: "...",
  chains: [sepolia, EDUChainTestnetNetwork, SonicNetwork],
  ssr: true,
});
```

`sepolia` comes from `viem/chains`; `EDUChainTestnetNetwork` (`656476`) and
`SonicNetwork` (`57054`) are declared in the same file as
`satisfies Chain`. `ssr: true` is set because the application uses the Next.js
App Router. A `SwitchChain` component renders the registered chains from
`useSwitchChain()` and carries faucet links, since all three are testnets.

## Consequences

Wallet choice, connection state, and the switch-chain prompt came with the
library. `SwitchChain` maps over `chains` from `useSwitchChain()` and calls
`switchChain({ chainId })` — the whole network-switching feature is a few lines,
and the wallet handles adding an unknown network itself.

Defining chains in code let unsupported networks appear as first-class options.
EDU Chain and Sonic Blaze are presented in the same list as Sepolia, so a user
who has never heard of either can reach them from the connect modal. Together
with the faucet links in `SwitchChain`, a visitor with an empty wallet can get
from arrival to a funded testnet account without leaving the guided path.

The `projectId` is committed in source. WalletConnect project IDs are public by
design — they identify the application to the relay rather than authenticate it
— but having it inline rather than in `NEXT_PUBLIC_WALLETCONNECT_PROJECT_ID`
means staging and production cannot be told apart in the project's own metrics.
This is the third of the three items in
[`../08-future-work.md`](../08-future-work.md) item 6, and the one whose
treatment differs from the other two.

Chain definitions are maintained in two places. `src/config/chain.ts` exports
`MantaPacificNetwork` (`3441006`), `SonicNetwork` (`57054`), and `LiskNetwork`
(`4202`); the active configuration imports none of them — its import line is
commented out — and redeclares Sonic locally instead. A reader looking for the
chain list can reasonably find the wrong file, and the duplication is where
`SonicNetwork.nativeCurrency.name` came to read `"Manta Pacific Sepolia
Testnet"`: the Sonic definition sits directly below a commented-out Manta block
it was adapted from. The chain ID, symbol, and RPC are Sonic's; only the display
name carries the residue. Both are described in
[`../03-components/web-app.md`](../03-components/web-app.md).

The alternative wallet layer is present but inert. `@xellar/kit` is installed
and its configuration is written and commented out, so the dependency is carried
without being used.
