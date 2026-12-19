"""MCP server tests: authentication, tool discovery, per-user scoping, input validation."""
import asyncio
import json

import httpx
from mcp import ClientSession
from mcp.client.streamable_http import streamablehttp_client

from tests.conftest import OTHER_TOKEN, READONLY_TOKEN, STAFF_TOKEN, STUDENT_TOKEN


def run(url, token, fn):
    async def go():
        async with streamablehttp_client(url, headers={"Authorization": f"Bearer {token}"}) as (r, w, _):
            async with ClientSession(r, w) as s:
                await s.initialize()
                return await fn(s)
    return asyncio.run(go())


def call(stack, token, name, args):
    res = run(stack["url"], token, lambda s: s.call_tool(name, args))
    text = res.content[0].text if res.content else ""
    return res.isError, (json.loads(text) if not res.isError and text.startswith(("{", "[")) else text)


def test_missing_and_wrong_token_are_rejected(stack):
    for headers in ({}, {"Authorization": "Bearer wrong-token-0000000000000000"}, {"Authorization": "Basic abc"}):
        r = httpx.post(stack["url"], headers=headers, json={"jsonrpc": "2.0", "id": 1, "method": "tools/list"})
        assert r.status_code == 401 and "www-authenticate" in r.headers


def test_health_is_public_and_leaks_nothing(stack):
    r = httpx.get(stack["base"] + "/healthz")
    assert r.status_code == 200 and r.json() == {"status": "ok"}


def test_tools_are_discoverable_and_typed(stack):
    tools = run(stack["url"], STUDENT_TOKEN, lambda s: s.list_tools()).tools
    names = {t.name for t in tools}
    assert {"search_requests", "get_request", "list_attachments", "create_request", "update_request_status"} <= names
    for t in tools:
        assert t.description and t.inputSchema["type"] == "object"


def test_student_sees_only_own_requests(stack):
    err, data = call(stack, STUDENT_TOKEN, "search_requests", {})
    assert not err and data["count"] == 1 and data["requests"][0]["id"] == stack["ahmed"]


def test_student_cannot_read_someone_elses_request(stack):
    err, msg = call(stack, STUDENT_TOKEN, "get_request", {"request_id": stack["sara"]})
    assert err and "not found" in msg.lower()
    err, msg = call(stack, STUDENT_TOKEN, "list_attachments", {"request_id": stack["sara"]})
    assert err and "not found" in msg.lower()


def test_staff_sees_everything(stack):
    err, data = call(stack, STAFF_TOKEN, "search_requests", {})
    assert not err and data["count"] >= 2


def test_create_uses_identity_from_token(stack):
    err, data = call(stack, OTHER_TOKEN, "create_request",
                     {"title": "Broken chair", "description": "Room 12 chair is broken", "category": "facilities"})
    assert not err
    row = stack["db"][data["id"]]
    assert row["requester_email"] == "sara@student.edu" and row["requester_name"] == "Sara"


def test_student_cannot_change_status_but_staff_can(stack):
    err, msg = call(stack, STUDENT_TOKEN, "update_request_status", {"request_id": stack["ahmed"], "status": "resolved"})
    assert err and "staff" in msg.lower()
    err, data = call(stack, STAFF_TOKEN, "update_request_status", {"request_id": stack["ahmed"], "status": "in_progress"})
    assert not err and data["status"] == "in_progress"


def test_readonly_token_cannot_write(stack):
    err, msg = call(stack, READONLY_TOKEN, "create_request",
                    {"title": "abc", "description": "abcdef", "category": "it_support"})
    assert err and "read-only" in msg.lower()
    err, _ = call(stack, READONLY_TOKEN, "search_requests", {})
    assert not err


def test_server_side_validation(stack):
    err, msg = call(stack, STAFF_TOKEN, "get_request", {"request_id": "x" * 36})
    assert err and "uuid" in msg.lower()
    err, _ = call(stack, STAFF_TOKEN, "update_request_status", {"request_id": stack["ahmed"], "status": "hacked"})
    assert err
    err, _ = call(stack, STAFF_TOKEN, "search_requests", {"limit": 5000})
    assert err
    err, _ = call(stack, STUDENT_TOKEN, "create_request", {"title": "x", "description": "y", "category": "z"})
    assert err


def test_server_refuses_to_start_without_tokens():
    import server
    assert server.load_tokens("") == []
    import pytest
    with pytest.raises(ValueError):
        server.load_tokens("short|staff|a@b.edu")
