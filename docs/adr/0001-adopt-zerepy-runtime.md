# 0001. Adopt ZerePy as the agent runtime

**Status:** Accepted
**Date:** 2025-04

## Context

IDLE-AI's premise is that an agent is worth owning a piece of. That premise
needs an agent that actually does something: one that can hold a conversation
through a large language model, and — for the platform's ambitions — post to
social platforms and act on-chain on its own behalf.

Building that surface is a substantial undertaking. Each LLM provider has its
own client, its own parameter names, and its own failure modes. Each social
platform has its own authentication and its own rate limits. A framework that
covers a dozen of them is months of work before the first agent says anything,
and it is work that has been done before, in public, by several teams.

None of it is what makes a launchpad distinctive. What distinguishes IDLE-AI is
the token layer — a factory that deploys an ERC-20 per agent, an on-chain
catalogue, an interface that makes both approachable to someone who has not done
either before. The connector surface is a prerequisite for that, not the product
of it.

ZerePy was available, MIT licensed, authored by the Blorm team, and built
around exactly the abstraction the platform needed: a `BaseConnection` interface
with a manager that registers and dispatches to implementations of it.

## Decision

Adopt ZerePy largely as it stands as the Agent Runtime, and supply IDLE-AI's own
agent configuration on top of it.

What is kept from upstream: the connection architecture (`base_connection.py`,
`connection_manager.py`, and the connector modules), the CLI, the action
handler, the agent loop, and the FastAPI server in `src/server/app.py`.

What IDLE-AI supplies: the agent definitions in `agents/` — `IDLE AI.json` and
`idle.json` — which name the platform's agent, its character, and the single
`openai` connection it configures.

## Consequences

Roughly twenty external integrations arrived at once. The runtime can speak to
ten LLM providers, four social platforms, and five chains without IDLE-AI having
written a client for any of them. The platform's own effort concentrated on the
contracts and the interface, which is where its distinctive design lives — and
the three-deployable architecture in [`../02-containers.md`](../02-containers.md)
is a direct result: one of the three was adopted rather than built.

The runtime's architecture is upstream's to change. Improvements to the
connection layer come from tracking ZerePy rather than from local work, and any
local change to that layer is a divergence to be maintained.

No record exists of which upstream revision was forked. There is no upstream
remote, no submodule, and no pinned commit, so reconciling with later ZerePy
work is a manual tree comparison —
[`../08-future-work.md`](../08-future-work.md) item 9.

Residual upstream identifiers remain visible in the repository.
`pyproject.toml` still declares `name = "ZerePy"` with Blorm's authors, and
`idle.json`'s biography still contains ZerePy's example text describing the
agent as a showcase for ZerePy's capabilities. These are the clearest evidence
of the decision, and they are also the reason it needs stating: a reader
encountering `ZerePyServer` in the source deserves to know why it is there.

Attribution is therefore a standing documentation obligation, and the MIT
licence makes it a requirement rather than a courtesy. It is discharged in
[`../03-components/agent-runtime.md`](../03-components/agent-runtime.md), which
opens with provenance before describing any design, and it is why every document
in this repository that mentions the runtime names ZerePy alongside it.
