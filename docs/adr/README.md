# Architecture Decision Records

These records are **retrospective**. IDLE-AI was built before this documentation
existed, so none of them were written at the moment the choice was made. Each
one reconstructs a decision that is visible in the shipped system — in the
contracts, the runtime, the frontend, and the repository layout — and states the
forces that make it a reasonable choice, what it bought, and what it cost.

Every record follows the same three-part shape:

- **Context** — the forces in play when the decision was taken.
- **Decision** — what was chosen.
- **Consequences** — what it bought, what it cost, and what follows from it.

All ten are marked `Accepted`, because all ten are what the system currently
does. Where a consequence has an open follow-up, the record links to the
corresponding numbered item in [`../08-future-work.md`](../08-future-work.md).

## Index

| # | Record | Decision in one line |
|---|---|---|
| 0001 | [Adopt ZerePy as the agent runtime](0001-adopt-zerepy-runtime.md) | Take an existing MIT-licensed agent framework rather than build a connector layer. |
| 0002 | [One ERC-20 per agent, deployed by an on-chain factory](0002-token-per-agent-factory.md) | Every agent gets a real, separately deployed ERC-20. |
| 0003 | [Charge for agent creation in the platform token](0003-pay-in-platform-token.md) | Creation is paid in `IDL`, and the payment sizes the creator's allocation. |
| 0004 | [Fixed 1,000,000,000 supply for every launched token](0004-fixed-supply-per-token.md) | Supply is a constant, not a per-launch parameter. |
| 0005 | [Store agent metadata on-chain in the factory](0005-on-chain-agent-metadata.md) | The catalogue is the contract; only icons go to IPFS. |
| 0006 | [Deploy across four testnets rather than committing to one](0006-four-testnet-deployment.md) | Ship to every ecosystem the platform was courting. |
| 0007 | [Hardhat with TypeScript as the contract toolchain](0007-hardhat-typescript.md) | One language across contracts tests and frontend. |
| 0008 | [RainbowKit as the wallet layer](0008-rainbowkit-wallet-layer.md) | Wallet choice and chain switching come from the library. |
| 0009 | [Server-side API routes as the bridge to the agent runtime](0009-api-routes-as-agent-bridge.md) | The browser talks only to its own origin. |
| 0010 | [Three separate repositories rather than a monorepo](0010-three-repositories.md) | One toolchain per repository, and a clean seam against upstream. |
