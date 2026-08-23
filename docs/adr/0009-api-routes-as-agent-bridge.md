# 0009. Server-side API routes as the bridge to the agent runtime

**Status:** Accepted
**Date:** 2025-04

## Context

The Agent Runtime is a Python service on a different host from the web
application, and the browser needs to reach it in order for anyone to have a
conversation with an agent.

Calling it directly from the browser was the simplest option and had two
consequences the platform did not want. It publishes the runtime's address to
every visitor, and the runtime's HTTP surface is not a public API: alongside
`/chat` it exposes `/agent/start`, `/agent/stop`, `/agents/{name}/load`, and
`/connections/{name}/configure`, which are operator endpoints. It would also
require CORS configuration on the runtime for whatever origins the frontend is
served from.

The application already runs a Next.js server, so it already has a place to put
server-side code — and it was already using one for `POST /api/pinata`, for the
same reason: to keep a credential off the client.

## Decision

Two Next.js route handlers bridge to the runtime, and the browser talks only to
its own origin.

`POST /api/chat` takes `{ message }` from the client, forwards
`{ prompt: message }` to the runtime's `/chat`, and returns
`{ content: data.response }`. `POST /api/agent` takes `{ agent }`, calls
`/agents/${agent}/load`, and returns `{ content: data.status }`. Both wrap the
call and answer `500 { error: "Failed to generate response" }` on any failure.

The runtime's other eight routes are not proxied.

## Consequences

The runtime's address and shape stay server-side. The browser knows two paths on
its own origin and nothing about what serves them, so the operator endpoints are
not advertised to visitors and no CORS configuration is needed on the runtime.

The response surface is deliberately narrow. Each handler returns exactly one
field of the runtime's reply — `data.response` and `data.status` — so the
interface depends on two strings rather than on the runtime's full response
shape. That is a genuinely useful seam given that the runtime is upstream's code
([ADR 0001](0001-adopt-zerepy-runtime.md)): an upstream change to the response
body is absorbed in one line of one route handler.

The two halves of the system are joined at exactly one place. This is what makes
the boundary in [`../06-security-model.md`](../06-security-model.md) simple to
state — the contracts and the runtime share no trust relationship, and every
byte between the AI layer and everything else passes through these two files.

The runtime's hostname is a committed constant rather than configuration. It is
written as a string literal in both route files, duplicated between them, and
not read from the environment — so changing it means editing source and
redeploying.

The current value is a free-tier tunnel. Free ngrok hostnames change whenever
the tunnel restarts, so the link is as durable as one tunnel session; when it
cycles, both routes return their shared `500` until the source is updated. The
shared error message also means the interface cannot distinguish an unreachable
runtime from a failed completion. This is
[`../08-future-work.md`](../08-future-work.md) item 4, and it is a property of
the value rather than of the decision — the same two handlers reading a base URL
from the environment would resolve it.
