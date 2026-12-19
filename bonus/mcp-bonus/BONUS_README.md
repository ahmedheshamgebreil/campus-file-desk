# Campus File Desk - AI Agent and MCP bonus

Extends the core project with: (1) an **MCP server** (Streamable HTTP, bearer-token auth, per-user scoping) deployed behind HTTPS,
(2) an **AI agent** inside the app that discovers its tools from the MCP server and runs a tool-calling loop,
(3) the same server used from **Claude** (custom connector) and **Codex** (MCP client).
Diagram: `docs/bonus_architecture.png`. The core project works without any of this (the bonus is extra containers).

## Deployed demo (recorded in the demo video)
* MCP endpoint used in the video: `https://3-92-187-201.sslip.io/mcp` (Streamable HTTP, bearer token required; an unauthenticated request returns `401`).
* The EC2 public IP is not an Elastic IP, so it changes after every stop/start of the AWS Learner Lab; the hostname is `<ip-with-dashes>.sslip.io`, so it changes with it. Tokens are never stored in this repository (they live only in the server's git-ignored `.env`).
* Verified working clients: the in-app agent (`/api/agent`), a Claude custom connector and Codex CLI (`bearer_token_env_var`), all against the same server.
* The `bonus/mcp-bonus` folder contains the core project (Milestone C sources and docs) plus the bonus additions listed below; the core project is submitted separately.

## What is in the repo
| Path | Purpose |
|---|---|
| `source/phaseb_complete/mcp_server/` | MCP server (`server.py`), its Dockerfile and requirements |
| `source/phaseb_complete/app/agent.py` | AI agent (MCP client + tool-calling loop) and `POST /api/agent` |
| `source/phaseb_complete/Caddyfile` | HTTPS reverse proxy: only `/mcp` and `/healthz` are exposed |
| `source/phaseb_complete/compose.yaml` | adds `mcp` (internal only) and `caddy` (80/443) services |
| `source/phaseb_complete/scripts/mcp_demo.py` | demo/smoke client: 401 checks, discovery, chained calls, role limits |
| `source/phaseb_complete/tests/` | 23 automated tests (`pytest -q`) |
| `source/phaseb_complete/.env.example` | all variables; `.env` is git-ignored |

## Tools (all call the application's REST API, never the database)
| Tool | Type | Description | Inputs (typed, validated server-side) |
|---|---|---|---|
| `search_requests` | read | Search requests by text/status/category | `query` str<=100, `status` enum, `category` str<=80, `limit` int 1-50 |
| `get_request` | read | Full details of one request | `request_id` UUID |
| `list_attachments` | read | Attachment metadata (no file content) | `request_id` UUID |
| `create_request` | create | New request for **the calling user** (name/e-mail come from the token, not the model) | `title` 3-160, `description` 3-5000, `category` 2-80 |
| `update_request_status` | update | Change status, **staff only** | `request_id` UUID, `status` enum open/in_progress/resolved/closed |

## Security model
* Every request needs `Authorization: Bearer <token>`; missing/wrong token -> **401** (compared in constant time). Only `/healthz` is public and returns nothing sensitive.
* Each token maps to a **user and role** (`MCP_TOKENS`): `student` sees/creates only their own requests (matched by e-mail; other users' ids answer "not found" so existence does not leak), `staff` sees all and may change status, `readonly` can only use read tools (safe token for demos).
* The agent in the app forwards **the caller's own token**, so it has exactly the caller's permissions.
* Inputs validated by typed schemas **and** again in code (UUID, enums, lengths, ownership). Tool results are treated as untrusted data: the agent's system prompt forbids following instructions found in them, and the MCP server instructions say the same.
* Secrets only in `.env` (git-ignored); `.env.example` has placeholders. The server refuses to start with no tokens, and rejects tokens shorter than 16 chars. Audit log line per tool call: tool, caller e-mail/role, status; tokens are never logged.
* Network: only 443 (and 80 for the certificate challenge) reach the MCP server through Caddy; port 8001 and PostgreSQL 5432 are never published. Host header allow-list (`MCP_ALLOWED_HOSTS`) is enabled by compose.

## Prerequisites
Docker + Compose, a public EC2 host, an LLM API key from any OpenAI-compatible provider (Groq/Gemini free tiers work; Ollama works for local), and a hostname. **No domain?** use `<ip-with-dashes>.sslip.io`, e.g. `54-87-134-137.sslip.io` resolves to that IP and Caddy can get a real certificate for it.

## Configure
```bash
cd source/phaseb_complete
cp .env.example .env
# 1) database password + data dir as in the core project (see README.md)
# 2) MCP_DOMAIN=<your host>.sslip.io
# 3) tokens: generate one per person and put them in MCP_TOKENS  (format token|role|email|name, comma separated)
openssl rand -hex 24          # run once per token
# 4) LLM_BASE_URL / LLM_API_KEY / LLM_MODEL
```
## Run the tests locally (no Docker, no cloud)
```bash
cd source/phaseb_complete
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt -r mcp_server/requirements.txt
pytest -q                      # 23 passed
```
## Run the full stack
`docker compose up --build -d` (needs `.env`; with `MCP_DOMAIN=localhost` Caddy serves a local self-signed certificate). To try the MCP server without Caddy, temporarily add `ports: ["8001:8001"]` to the `mcp` service and run
`MCP_URL=http://127.0.0.1:8001/mcp STUDENT_TOKEN=... STAFF_TOKEN=... python3 scripts/mcp_demo.py` (`pip install "mcp<2" httpx`).

## Deploy on the project's EC2
1. Security group: add inbound **TCP 443** and **TCP 80** from anywhere (80 only for the certificate challenge/redirect). Keep 22 restricted. Do not open 8001 or 5432.
2. Copy the project to the instance (as in the core README), create `.env`, then `docker compose up --build -d`.
3. Check: `curl https://<MCP_DOMAIN>/healthz` -> `{"status": "ok"}`; `curl -i -X POST https://<MCP_DOMAIN>/mcp` -> **401**.
4. **MCP URL:** `https://<MCP_DOMAIN>/mcp` (port 443, Streamable HTTP).
5. After every EC2 stop/start the public IP changes: update `MCP_DOMAIN` (the sslip.io name) and re-run `docker compose up -d`; update the connector URLs.

## Use it
**App agent:** open `http://<ip>:8000/`, paste a token in "AI assistant", ask e.g. *"Find my open laboratory requests and show the newest one"* - the page lists the tools discovered and each tool call.

**Claude (custom connector):** Settings -> Connectors -> Add custom connector -> name `Campus File Desk`, URL `https://<MCP_DOMAIN>/mcp`, advanced/authentication: add header `Authorization` = `Bearer <token>` (not OAuth) -> enable it in a chat and ask it to search or create a request. (Free accounts allow one custom connector; to edit, remove and re-add.)

**Codex:**
```bash
export CAMPUSDESK_MCP_TOKEN="<token>"          # never write it in the file
```
```toml
# ~/.codex/config.toml
[mcp_servers.campus_file_desk]
url = "https://<MCP_DOMAIN>/mcp"
bearer_token_env_var = "CAMPUSDESK_MCP_TOKEN"
```
Start Codex, run `/mcp` to confirm the server and five tools are listed, then ask it to "search my open requests".

**Scripted check:** `MCP_URL=https://<MCP_DOMAIN>/mcp STUDENT_TOKEN=... STAFF_TOKEN=... python3 scripts/mcp_demo.py`

## Troubleshooting
| Symptom | Cause / fix |
|---|---|
| Claude cannot connect | URL must be public HTTPS on 443 with the `/mcp` path; no `:8443`, no private IP; check `curl -i https://<domain>/mcp` returns 401 |
| Certificate errors | Ports 80/443 open? `MCP_DOMAIN` must resolve to the current public IP (sslip.io: dashes, not dots) |
| 401 from everything | token has a typo, or `.env` changed without `docker compose up -d` |
| 421 Misdirected | `MCP_DOMAIN` does not match the Host header used; fix `.env` and recreate the `mcp` container |
| Agent: 503 LLM_API_KEY | set `LLM_API_KEY` in `.env` and recreate `app` |
| Agent: 502 | provider/model name wrong or rate-limited; check `docker compose logs app` |
| Tool says "Request not found" | you are a student asking about someone else's request (by design) |

## Tests
`pytest -q` -> 23 passed locally (auth rejection, discovery, student isolation, staff/readonly rules, validation, agent chaining with a scripted LLM, agent inherits caller permissions, hallucinated-tool guard, bad token -> 401). Also run end to end on a real PostgreSQL with the real app, MCP server and `scripts/mcp_demo.py` before packaging.

## Honest limits
No user login in the core app: identity comes only from MCP tokens (tokens are created by the operator). Tokens live in `.env` (rotate by editing it and recreating the container). `search_requests` filters in the MCP server after fetching all requests (fine for an MVP dataset).
