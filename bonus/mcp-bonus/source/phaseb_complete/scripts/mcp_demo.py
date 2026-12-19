#!/usr/bin/env python3
"""Demo / smoke client for the MCP server (works from any machine: pip install "mcp<2" httpx).

  MCP_URL=https://<domain>/mcp STUDENT_TOKEN=... STAFF_TOKEN=... python3 scripts/mcp_demo.py

Shows: (1) a request without a token is rejected (401), (2) a wrong token is rejected,
(3) tool discovery, (4) a chained multi-step flow, (5) per-user isolation and role limits.
Tokens are read from the environment and never printed.
"""
import asyncio
import json
import os
import sys

import httpx
from mcp import ClientSession
from mcp.client.streamable_http import streamablehttp_client

URL = os.environ.get("MCP_URL", "http://127.0.0.1:8001/mcp")
STUDENT = os.environ.get("STUDENT_TOKEN", "")
STAFF = os.environ.get("STAFF_TOKEN", "")


def show(title):
    print(f"\n=== {title}")


async def session_for(token, fn):
    async with streamablehttp_client(URL, headers={"Authorization": f"Bearer {token}"}) as (r, w, _):
        async with ClientSession(r, w) as s:
            await s.initialize()
            return await fn(s)


async def call(s, name, args):
    res = await s.call_tool(name, args)
    text = res.content[0].text if res.content else ""
    print(f"  -> {name}({json.dumps(args)}) {'ERROR' if res.isError else 'ok'}: {text[:160]}")
    return None if res.isError else json.loads(text)


async def main():
    if not (STUDENT and STAFF):
        sys.exit("Set STUDENT_TOKEN and STAFF_TOKEN")
    show("1. No token / wrong token must be rejected")
    body = {"jsonrpc": "2.0", "id": 1, "method": "tools/list"}
    for label, hdr in (("no token", {}), ("wrong token", {"Authorization": "Bearer not-a-real-token-123456"})):
        r = httpx.post(URL, json=body, headers=hdr, timeout=15)
        print(f"  {label}: HTTP {r.status_code} {r.text[:80]}")

    show("2. Tool discovery (student token)")
    tools = await session_for(STUDENT, lambda s: s.list_tools())
    for t in tools.tools:
        print(f"  - {t.name}: {(t.description or '').splitlines()[0]}")

    show("3. Multi-step flow as a student: create -> search -> get")
    async def student(s):
        made = await call(s, "create_request", {"title": "Demo: projector flickers", "description": "Lab 3 projector flickers after 10 minutes", "category": "laboratory"})
        found = await call(s, "search_requests", {"query": "projector"})
        await call(s, "get_request", {"request_id": found["requests"][0]["id"]})
        return made["id"]
    rid = await session_for(STUDENT, student)

    show("4. Role limits: student cannot change status; staff can")
    await session_for(STUDENT, lambda s: call(s, "update_request_status", {"request_id": rid, "status": "resolved"}))
    await session_for(STAFF, lambda s: call(s, "update_request_status", {"request_id": rid, "status": "in_progress"}))

    show("5. Isolation: student search returns only their own requests; staff sees all")
    mine = await session_for(STUDENT, lambda s: call(s, "search_requests", {}))
    allr = await session_for(STAFF, lambda s: call(s, "search_requests", {}))
    print(f"  student sees {mine['count']} request(s); staff sees {allr['count']}")

asyncio.run(main())
