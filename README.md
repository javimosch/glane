# glane

**Agent-first, graph-first knowledge engine in one static binary. There is no UI.**

glane (*glaner* = to glean) gathers knowledge from your repos into a versioned graph you can search, query, and pack into a token-budgeted **context** before an agent starts work. Clean-room design inspired by [Cognee](https://github.com/topoteretes/cognee) ideas — redesigned from first principles for the [machin](https://github.com/javimosch/machin) / [cli-specs](https://cli-specs.intrane.fr/) ecosystem.

**Self-hosted OSS only.** No hosted cloud product for now — you run the binary where your files are.

```sh
glane init
glane sync .
glane context "how does sync handle deletions?" --budget 2000
glane serve --port 7670   # HTTP + MCP for agents
```

## Telemetry

glane sends one anonymous usage event per invocation: version, os/arch, which
verb ran, and whether it failed. **It never sends anything it indexed** — no
file names, no paths, no chunks, no queries, no identity. `glane telemetry`
prints the exact payload, built by the same code that sends it.

```sh
GLANE_TELEMETRY=0 glane search ...     # off, per invocation
DO_NOT_TRACK=1 glane search ...        # honoured
glane telemetry --telemetry-off        # off, persistently
GLANE_TELEMETRY_URL=https://you/t      # or your own collector
```

CI is detected and defaults to off. It never blocks (a hung collector costs two
seconds, once), never retries, never changes an exit code, never touches stdout.
Contract: [cli-telemetry-spec](https://github.com/javimosch/cli-telemetry-spec).

## Why glane

| Pillar | What it means |
|---|---|
| **Graph is truth** | docs / chunks / nodes / edges / commits in `.glane/`; BM25 + vectors are rebuildable caches |
| **Deterministic first** | markdown / code / JSON extractors with zero LLM; optional embeddings later |
| **Versioned knowledge** | every sync/commit/forget is a generation → `log` / `diff` / honest `forget` |
| **Agent-native** | JSON stdout, typed errors, semantic exits 80–119, embedded `guide` + `help-json` |
| **One binary** | pure [MFL](https://github.com/javimosch/machin), ~240 KB native, no Docker / Postgres / vector DB to boot |

## Quickstart

Site: [javimosch.github.io/glane](https://javimosch.github.io/glane/) · Changelog: [site](https://javimosch.github.io/glane/changelog.html) · [CHANGELOG.md](CHANGELOG.md)

Linux x86_64 binary — statically linked, **no runtime dependencies and no glibc
floor** (Alpine and `FROM scratch` included):

```sh
curl -fsSL https://github.com/javimosch/glane/releases/latest/download/glane-linux-x86_64 -o glane
chmod +x glane
./glane init
./glane sync .
./glane search "error handling" --limit 5
./glane context "explain the store layout" --budget 1500 --mode lexical
./glane guide --human
```

> Releases before v0.7.1 shipped a **dynamically** linked binary here — libssl,
> libcrypto and glibc 2.34+ — under a headline promising "one static binary". It
> would not have started on Debian 11, Ubuntu 20.04, RHEL 8 or Alpine.
> `./release.sh` now refuses to produce a binary that is not static.

Or build from source (needs [machin](https://github.com/javimosch/machin)):

```sh
git clone https://github.com/javimosch/glane.git
cd glane && ./build.sh
```

Composable plumbing:

```sh
glane scan . | glane chunk | glane extract | glane commit
```

## Commands (porcelain)

| Command | Role |
|---|---|
| `sync <path>` | scan → chunk → extract → commit (incremental) |
| `search <q>` | BM25 / semantic / hybrid (`--mode`) |
| `query …` | graph: `neighbors` / `path` / `subgraph` |
| `context <task>` | **killer verb** — budgeted context pack + citations |
| `log` / `diff` / `forget` | generations + honest delete |
| `embed` | optional int8 vectors (localhost only, **hard max 10**/run — smoke-safe) |
| `serve` | sequential HTTP + `POST /mcp` |
| `bench` | laptop-friendly self-benchmark (default 1000 docs, sequential) |
| `guide` / `help-json` | embedded operator manual |
| `update [--check|--force]` | sha256 content-hash update, candidate smoke test, atomic `.bak` swap |

Full catalog: `glane help-json`. Machine manual: `glane guide`.

## Self-update

`glane update` fetches the public `version.json` manifest, compares `sha256[:12]`,
verifies the full SHA-256 when present, runs the candidate's `glane version`, then
atomically swaps it with a `.bak` rollback. `glane update --check` exits `0` when
current and `5` when an update is available; `--force` repairs a matching install.
The passive stderr nudge is hourly and can be disabled with `GLANE_NO_NUDGE=1`.
For a self-hosted manifest, set `GLANE_VERSION_URL` and `GLANE_DIST` to the exact
artifact served by its `download` URL; `/version.json` fails closed when `GLANE_DIST`
is missing. Insecure HTTP is test-only via `GLANE_ALLOW_INSECURE_UPDATE=1`.

## HTTP + MCP

```sh
glane serve --port 7670
```

| Route | Purpose |
|---|---|
| `GET /health` | liveness |
| `GET /status` | store stats |
| `POST /v1/search` | `{query, limit?, mode?}` |
| `POST /v1/context` | `{task, budget?, seeds?, depth?, mode?}` |
| `POST /v1/query` | `{op: neighbors\|path\|subgraph, …}` |
| `POST /mcp` | MCP JSON-RPC: `initialize`, `tools/list`, `tools/call` |

MCP tools: `glane_context`, `glane_search`, `glane_status`, `glane_query`.

## Benchmarks (self-hosted, sequential)

`glane bench --docs N` (N ≤ 5000). Measured on a laptop, synthetic corpus, graph extract included — not a marketing peak:

Example on a laptop (`glane bench --docs 200`, sequential, graph extract included):

```json
{"docs":200,"cold_sync_ms":449,"incr_sync_ms":133,"search_p95_ms":3,"context_ms":5,"context_chunks":11}
```

Re-run on your machine: `glane init && glane bench --docs 1000`.

## Embeddings (optional)

Contract: OpenAI-compatible `POST /v1/embeddings` via `GLANE_EMBED_URL` (default `http://127.0.0.1:8095/v1/embeddings`).

- **Host must be localhost / 127.0.0.1**
- **Hard max 10 vectors per `glane embed`**
- Default dim 64 (`GLANE_EMBED_DIM`), text truncated (`GLANE_EMBED_MAXCHARS`)
- `sync` never auto-embeds

Vectors are an int8 cache — delete `vectors.jsonl` anytime; the graph remains.

## vs Cognee (short)

See [docs/vs-cognee.md](docs/vs-cognee.md). Headline: time-to-first-answer from zero is `init && sync && search` in one binary vs docker-compose + Postgres + vector DB + Python + LLM keys.

## Project status

OSS **self-hosted only** (MIT). Docs: [javimosch.github.io/glane](https://javimosch.github.io/glane/). Roadmap: [ROADMAP.md](ROADMAP.md). Changelog: [CHANGELOG.md](CHANGELOG.md) · [HTML](https://javimosch.github.io/glane/changelog.html). Agent brief: [llms.txt](llms.txt).

## Develop

```sh
./build.sh
./test.sh          # unit tests (offline; no machweb)
./glane version
```

Max ~500 LOC per `.src` file. Store I/O lives in `src/store.src` only.
