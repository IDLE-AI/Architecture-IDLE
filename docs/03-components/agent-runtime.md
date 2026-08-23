# Agent Runtime

## Provenance

**The Agent Runtime is ZerePy.** `AIAgent-IDLE` is an adoption of ZerePy, an
open-source agent framework released under the MIT licence and authored by the
Blorm team. Its architecture — the connection system, the connection manager,
the CLI, and the FastAPI server — is upstream's work. This section states that
first, before any description of design, because most of what follows describes
software IDLE-AI adopted rather than wrote.

Four pieces of evidence in the repository establish this directly:

1. **`pyproject.toml`** declares `name = "ZerePy"`, `version = "0.1.0"`,
   `description = "A launch-pad for AI agents"`, `license = "MIT License"`, and
   five authors at `blorm.xyz`.
2. **The README** states that the framework is built from a modularised version
   of the Zerebro backend, and refers to launching an agent "With ZerePy".
3. **`src/server/app.py`** defines the FastAPI application in a class named
   `ZerePyServer`.
4. **`agents/idle.json`** retains ZerePy's example biography, whose first line
   describes the agent as the example created to showcase ZerePy's capabilities.

What IDLE-AI contributes at this layer is configuration, not framework: the
platform's own agent definitions under `agents/`. Everything else in this
document describes upstream design, and is documented here because the platform
depends on it — not because it is IDLE's. The reasoning behind adopting rather
than building, and the obligations that follow, are recorded in
[ADR 0001](../adr/0001-adopt-zerepy-runtime.md).

## Runtime shape

A Poetry project pinned to `python = ">=3.10,<3.11"`, with `package-mode = false`
— it is run from a checkout rather than installed as a library.

The HTTP surface is optional. An extra named `server` pulls in `fastapi` and
`uvicorn`, so the same codebase runs either as an interactive CLI or as a
service. IDLE-AI runs it as a service, because the web application's two route
handlers need HTTP endpoints to call.

Packaging for a host is provided two ways: a `Dockerfile` for a container
runtime, and a `replit.nix` for a hosted development environment. The
dependency set reflects the breadth of the connection layer — `openai`,
`anthropic`, `farcaster`, `web3`, `solana`, `solders`, the `goat-sdk` family,
`aiohttp`, and `prompt-toolkit` among others.

`src/` is organised as `cli.py`, `agent.py`, `connection_manager.py`,
`action_handler.py`, `prompts.py`, plus `actions/`, `connections/`,
`constants/`, `helpers/`, `server/`, and `types/`.

## The connection system

This is the part of the runtime that made it worth adopting, and it is entirely
upstream's design.

`src/connections/base_connection.py` defines the abstraction. It declares two
dataclasses — `ActionParameter` (name, required, type, description) and `Action`
(name, parameters, description, with a `validate_params` method) — and the
abstract base class `BaseConnection` that every connector inherits from. A
connector therefore describes itself: it publishes the actions it supports and
the parameters each one takes, and those descriptions are what the CLI and the
HTTP surface enumerate.

`src/connection_manager.py` is the registry. It imports every connector class,
maps a configuration name to its class through `_class_name_to_type`, and holds
the live instances in `self.connections: Dict[str, BaseConnection]`. An agent's
`config` array names the connections it wants; the manager instantiates exactly
those.

Twenty-one concrete connectors ship in `src/connections/`, alongside
`base_connection.py`:

| Category | Modules |
|---|---|
| LLM providers | `openai_connection`, `anthropic_connection`, `groq_connection`, `together_connection`, `ollama_connection`, `xai_connection`, `eternalai_connection`, `galadriel_connection`, `hyperbolic_connection`, `perplexity_connection` |
| Inference and data | `allora_connection`, `goat_connection` |
| Social platforms | `twitter_connection`, `farcaster_connection`, `discord_connection`, `echochambers_connection` |
| Chains | `ethereum_connection`, `evm_connection`, `solana_connection`, `sonic_connection`, `monad_connection` |

`src/constants/networks.py` supplies the chain connectors with their endpoints:
`SONIC_NETWORKS` covers mainnet, testnet, and a custom entry, and `EVM_NETWORKS`
includes `ethereum` (chain `1`) and `base` (chain `8453`). Note that these are
the *runtime's* chain definitions, for a connector-driven agent that transacts
on its own behalf. They are unrelated to the networks IDLE-AI's own contracts
are deployed on, which are listed in [`../07-deployment.md`](../07-deployment.md).

## The HTTP surface

`src/server/app.py` defines the request models `ActionRequest`,
`ConfigureRequest`, and `PromptRequest`, the `ServerState` holder, and the
`ZerePyServer` class that mounts the routes.

| Method | Route | Purpose |
|---|---|---|
| `GET` | `/` | Server status, including whether an agent is loaded and running |
| `POST` | `/chat` | Send a prompt to the loaded agent and receive its response |
| `GET` | `/agents` | List the agent configurations available on the host |
| `POST` | `/agents/{name}/load` | Load one agent configuration and its connections |
| `GET` | `/connections` | List connections and their configuration status |
| `POST` | `/agent/action` | Execute one named action on one connection |
| `POST` | `/agent/start` | Start the agent loop |
| `POST` | `/agent/stop` | Stop the agent loop |
| `POST` | `/connections/{name}/configure` | Supply credentials for a connection |
| `GET` | `/connections/{name}/status` | Report one connection's status |

`ServerState` holds the currently loaded agent and coordinates the loop. When
started, `_run_agent_loop` executes on a background thread, so the loop and the
request handlers live in one process and share one loaded agent. There is no
persistence: restart the process and the loaded agent, its connections, and
anything the loop accumulated are gone.

Of these ten routes, the web application calls exactly two — `/chat` and
`/agents/{name}/load`. The remaining eight are operator surface, reached from
the host rather than from the platform.

## What is IDLE's here

The agent configuration, and only the agent configuration. `agents/` holds
`IDLE AI.json`, `idle.json`, `general.json`, `example.json`, `starter.json`, and
`eternalai-example.json`; the first two are the platform's own.

`idle.json` is short enough to characterise completely. It sets
`"name": "IDLE AI"`, a three-line `bio`, traits `Curious`, `Creative`,
`Innovative`, `Funny`, two placeholder `examples`, one `example_accounts` entry,
`"loop_delay": 900`, a single `config` entry naming `openai` with
`"model": "gpt-4o"`, `"use_time_based_weights": false`, and an empty
`time_based_multipliers`.

Two details of that file describe the runtime as it currently stands, and both
are worth stating plainly.

The `bio` still contains ZerePy's example text — its first line describes the
agent as the example created to showcase ZerePy's capabilities. The platform
agent's personality is, at present, the upstream sample's.

And `"tasks": []` is empty. `loop_delay` is set to 900 seconds, but the loop has
no tasks to perform, so the agent as configured has no autonomous behaviour. It
answers when prompted through `/chat`; it does not act on its own. The
connectors for Twitter, Farcaster, and Discord are present and available, but no
shipped configuration schedules anything through them.

## How the runtime joins the platform

Through two Next.js route handlers, and nothing else.

`POST /api/agent` calls `/agents/{name}/load`; `POST /api/chat` calls `/chat`.
Both are server-side, so the browser never addresses the runtime directly. Both
target a hardcoded tunnel hostname rather than configuration — see
[`../07-deployment.md`](../07-deployment.md) — and the bridge design is
[ADR 0009](../adr/0009-api-routes-as-agent-bridge.md).

The runtime holds no addresses for IDLE-AI's contracts, and no contract in the
set calls or verifies the runtime. An agent's `Behavior` string is written into
`TokenInfo` on-chain by the creator's transaction, while the runtime reads its
personality from JSON files on its own host; nothing carries the first into the
second. That gap is described in [`../05-data-model.md`](../05-data-model.md) and
its trust consequences in
[`../06-security-model.md`](../06-security-model.md).

One further consequence of adopting upstream wholesale: the repository carries
no record of which ZerePy revision it forked from — no submodule, no upstream
remote, no pinned commit — so reconciling with later upstream work is a manual
comparison. That is [`../08-future-work.md`](../08-future-work.md) item 9.

## Next

- [`web-app.md`](web-app.md) — the interface that calls this runtime.
- [`../05-data-model.md`](../05-data-model.md) — the agent JSON schema in full.
