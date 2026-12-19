"""Shared fixtures: stub application API + real MCP server, both on local ports (no database, no cloud)."""
import os
import socket
import sys
import threading
import time
import uuid
from datetime import datetime, timezone

import pytest
import uvicorn
from fastapi import FastAPI, HTTPException

ROOT = os.path.dirname(os.path.dirname(__file__))
sys.path.insert(0, os.path.join(ROOT, "mcp_server"))

STUDENT_TOKEN = "student-token-0123456789abcdef"
OTHER_TOKEN = "other-token-0123456789abcdefgh"
STAFF_TOKEN = "staff-token-0123456789abcdefgh"
READONLY_TOKEN = "readonly-token-0123456789abcdef"
TOKENS = ",".join([
    f"{STUDENT_TOKEN}|student|ahmed@student.edu|Ahmed",
    f"{OTHER_TOKEN}|student|sara@student.edu|Sara",
    f"{STAFF_TOKEN}|staff|lab@campus.edu|Lab Staff",
    f"{READONLY_TOKEN}|readonly|viewer@campus.edu|Viewer",
])


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def serve(asgi_app, port):
    server = uvicorn.Server(uvicorn.Config(asgi_app, host="127.0.0.1", port=port, log_level="warning"))
    t = threading.Thread(target=server.run, daemon=True)
    t.start()
    for _ in range(100):
        if server.started:
            return server
        time.sleep(0.05)
    raise RuntimeError("server did not start")


def make_stub_api():
    stub = FastAPI()
    db: dict[str, dict] = {}

    def now():
        return datetime.now(timezone.utc).isoformat()

    def seed(title, desc, name, email, cat):
        rid = str(uuid.uuid4())
        db[rid] = dict(id=rid, title=title, description=desc, requester_name=name, requester_email=email,
                       category=cat, status="open", created_at=now(), updated_at=now())
        return rid
    stub.state.seed = seed
    stub.state.db = db

    @stub.get("/api/requests")
    def lst():
        return list(db.values())

    @stub.get("/api/requests/{rid}")
    def get(rid: str):
        if rid not in db:
            raise HTTPException(404)
        return db[rid]

    @stub.post("/api/requests", status_code=201)
    def create(p: dict):
        return db[seed(p["title"], p["description"], p["requester_name"], p["requester_email"], p["category"])]

    @stub.patch("/api/requests/{rid}/status")
    def upd(rid: str, p: dict):
        if rid not in db:
            raise HTTPException(404)
        db[rid]["status"] = p["status"]
        return db[rid]

    @stub.get("/api/requests/{rid}/attachments")
    def atts(rid: str):
        return [{"id": str(uuid.uuid4()), "filename": "report.pdf", "content_type": "application/pdf",
                 "storage_mode": "local", "created_at": now()}]
    return stub


@pytest.fixture(scope="session")
def stack():
    api_port, mcp_port = free_port(), free_port()
    stub = make_stub_api()
    ahmed = stub.state.seed("Projector broken", "Lab 3 projector will not start", "Ahmed", "ahmed@student.edu", "laboratory")
    sara = stub.state.seed("VPN access", "Need VPN for thesis", "Sara", "sara@student.edu", "it_support")
    os.environ["APP_API_URL"] = f"http://127.0.0.1:{api_port}"
    os.environ["MCP_TOKENS"] = TOKENS
    import importlib
    import server
    importlib.reload(server)
    s1 = serve(stub, api_port)
    s2 = serve(server.build_app(), mcp_port)
    yield {"url": f"http://127.0.0.1:{mcp_port}/mcp", "base": f"http://127.0.0.1:{mcp_port}",
           "ahmed": ahmed, "sara": sara, "db": stub.state.db}
    s1.should_exit = s2.should_exit = True
