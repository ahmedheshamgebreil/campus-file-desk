"""Agent tests with a scripted fake LLM: tools are discovered from the MCP server and chained."""
import asyncio
import json

from fastapi.testclient import TestClient

from app import agent
from tests.conftest import STAFF_TOKEN, STUDENT_TOKEN


def scripted_llm(script):
    """script(messages) -> assistant message dict. Records the tool list the agent offered."""
    seen = {}

    async def llm(messages, tools):
        seen["tools"] = tools
        return {"choices": [{"message": script(messages)}]}
    return llm, seen


def tool_call(name, args, cid="c1"):
    return {"role": "assistant", "content": None,
            "tool_calls": [{"id": cid, "type": "function", "function": {"name": name, "arguments": json.dumps(args)}}]}


def last_tool_json(messages):
    body = [m for m in messages if m["role"] == "tool"][-1]["content"].split("\n", 1)[1]
    return json.loads(body)


def test_agent_chains_search_then_details_then_answers(stack):
    def script(messages):
        n = sum(1 for m in messages if m["role"] == "tool")
        if n == 0:
            return tool_call("search_requests", {"status": "open"})
        if n == 1:
            return tool_call("get_request", {"request_id": last_tool_json(messages)["requests"][0]["id"]}, "c2")
        return {"role": "assistant", "content": "Your newest open request is: " + last_tool_json(messages)["title"]}
    llm, seen = scripted_llm(script)
    out = asyncio.run(agent.run_agent("show my newest open request", STUDENT_TOKEN, llm=llm, mcp_url=stack["url"]))
    assert [s["tool"] for s in out["steps"]] == ["search_requests", "get_request"] and all(s["ok"] for s in out["steps"])
    assert "Projector broken" in out["answer"]
    offered = {t["function"]["name"] for t in seen["tools"]}           # discovered from MCP, not hard-coded
    assert offered == set(out["tools_discovered"]) and "create_request" in offered


def test_agent_inherits_callers_permissions(stack):
    def script(messages):
        if not any(m["role"] == "tool" for m in messages):
            return tool_call("update_request_status", {"request_id": stack["ahmed"], "status": "closed"})
        return {"role": "assistant", "content": "I am not allowed to change status."}
    llm, _ = scripted_llm(script)
    out = asyncio.run(agent.run_agent("close my request", STUDENT_TOKEN, llm=llm, mcp_url=stack["url"]))
    assert out["steps"][0]["ok"] is False and "staff" in out["steps"][0]["result_preview"].lower()


def test_agent_rejects_hallucinated_tool_and_stops_at_step_limit(stack):
    llm, _ = scripted_llm(lambda m: tool_call("delete_everything", {}))
    out = asyncio.run(agent.run_agent("x", STAFF_TOKEN, llm=llm, mcp_url=stack["url"]))
    assert out["steps"] and not any(s["ok"] for s in out["steps"])
    assert "step limit" in out["answer"].lower() and len(out["steps"]) == agent.MAX_STEPS


def test_agent_with_bad_token_is_401(stack):
    llm, _ = scripted_llm(lambda m: {"role": "assistant", "content": "hi"})
    try:
        asyncio.run(agent.run_agent("x", "wrong-token-0000000000000000", llm=llm, mcp_url=stack["url"]))
        assert False, "expected HTTPException"
    except Exception as exc:  # noqa: BLE001
        assert getattr(exc, "status_code", None) == 401


def test_agent_endpoint_requires_token_and_valid_message():
    from app.main import app
    c = TestClient(app)
    assert c.post("/api/agent", json={"message": "hi"}).status_code == 401
    assert c.post("/api/agent", json={"message": ""}, headers={"Authorization": "Bearer " + "x" * 20}).status_code == 422


def test_llm_errors_are_reported_not_hidden(stack):
    from fastapi import HTTPException

    async def broken_llm(messages, tools):
        raise HTTPException(status_code=503, detail="LLM_API_KEY is not configured on the server")
    try:
        asyncio.run(agent.run_agent("x", STAFF_TOKEN, llm=broken_llm, mcp_url=stack["url"]))
        assert False, "expected HTTPException"
    except HTTPException as exc:
        assert exc.status_code == 503 and "LLM_API_KEY" in exc.detail
