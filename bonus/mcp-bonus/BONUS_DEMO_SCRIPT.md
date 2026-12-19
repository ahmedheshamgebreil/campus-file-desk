# Demo video script (target 6-8 min) - hide tokens (paste them, never show .env)

1. **0:00 Architecture** (`docs/bonus_architecture.png`): containers, Caddy 443, where auth happens, no 8001/5432 exposed.
2. **0:45 Security group + compose**: only 443/80/22/8000 inbound; `docker compose ps` shows app, db, mcp, caddy.
3. **1:30 Rejected request**: `curl -i -X POST https://<domain>/mcp` -> 401; wrong token -> 401 (or run step 1 of `scripts/mcp_demo.py`).
4. **2:15 App agent**: open the app, paste the **student** token, ask "Find my open laboratory requests and show the newest one" -> page shows tools discovered and the chained calls (search_requests -> get_request). Then ask it to create a request, and to close one (denied: staff only).
5. **4:00 Claude**: enabled connector, ask "List my open requests, then create one about a broken projector in lab 3" -> tool calls visible.
6. **5:15 Codex**: `/mcp` listing the 5 tools, then "search requests about projector".
7. **6:15 Isolation**: staff token sees all requests, student token only their own; readonly token cannot create.
8. **7:00 Wrap-up**: `pytest -q` (21 passed), `docker compose logs mcp` showing audit lines without tokens.
