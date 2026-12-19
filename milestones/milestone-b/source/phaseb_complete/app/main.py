import os
import time
import uuid
import boto3
from datetime import datetime, timezone
from typing import Optional

import psycopg
from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field

DATABASE_URL = os.environ.get("DATABASE_URL", "postgresql+psycopg://campusdesk:campusdesk@db:5432/campusdesk")
# psycopg uses the standard PostgreSQL URL without SQLAlchemy's +psycopg suffix.
DB_URL = DATABASE_URL.replace("postgresql+psycopg://", "postgresql://")
STORAGE_MODE = os.environ.get("STORAGE_MODE", "local")
AWS_REGION = os.environ.get("AWS_REGION", "us-east-1")
S3_BUCKET = os.environ.get("S3_BUCKET", "")
S3_PREFIX = os.environ.get("S3_PREFIX", "campusdesk/")
PRESIGN_TTL_SECONDS = int(os.environ.get("PRESIGN_TTL_SECONDS", "300"))


app = FastAPI(title="Campus File Desk", version="0.1.0")


class RequestCreate(BaseModel):
    title: str = Field(min_length=1, max_length=160)
    description: str = Field(min_length=1, max_length=5000)
    requester_name: str = Field(min_length=1, max_length=120)
    requester_email: str = Field(min_length=3, max_length=240)
    category: str = Field(min_length=1, max_length=80)


class StatusUpdate(BaseModel):
    status: str


def connection():
    return psycopg.connect(DB_URL)


def init_db() -> None:
    with connection() as conn:
        conn.execute(
            """CREATE TABLE IF NOT EXISTS service_requests (
                id UUID PRIMARY KEY,
                title TEXT NOT NULL,
                description TEXT NOT NULL,
                requester_name TEXT NOT NULL,
                requester_email TEXT NOT NULL,
                category TEXT NOT NULL,
                status TEXT NOT NULL DEFAULT 'open',
                created_at TIMESTAMPTZ NOT NULL,
                updated_at TIMESTAMPTZ NOT NULL
            )"""
        )
        conn.execute(
            """CREATE TABLE IF NOT EXISTS attachments (
                id UUID PRIMARY KEY,
                request_id UUID NOT NULL REFERENCES service_requests(id) ON DELETE CASCADE,
                filename TEXT NOT NULL,
                content_type TEXT,
                storage_mode TEXT NOT NULL,
                object_key TEXT,
                local_path TEXT,
                created_at TIMESTAMPTZ NOT NULL
            )"""
        )


@app.on_event("startup")
def startup() -> None:
    last_error = None
    for _ in range(30):
        try:
            init_db()
            return
        except Exception as exc:  # database may still be starting
            last_error = exc
            time.sleep(2)
    raise RuntimeError(f"Database initialization failed: {last_error}")


@app.get("/health")
def health():
    with connection() as conn:
        conn.execute("SELECT 1")
    return {"status": "ok", "service": "campusdesk"}


@app.get("/api/requests")
def list_requests():
    with connection() as conn:
        rows = conn.execute(
            """SELECT id, title, description, requester_name, requester_email,
                      category, status, created_at, updated_at
               FROM service_requests ORDER BY created_at DESC"""
        ).fetchall()
    return [serialize_request(row) for row in rows]


@app.post("/api/requests", status_code=201)
def create_request(payload: RequestCreate):
    request_id = uuid.uuid4()
    now = datetime.now(timezone.utc)
    with connection() as conn:
        row = conn.execute(
            """INSERT INTO service_requests
               (id, title, description, requester_name, requester_email, category, status, created_at, updated_at)
               VALUES (%s, %s, %s, %s, %s, %s, 'open', %s, %s)
               RETURNING id, title, description, requester_name, requester_email, category, status, created_at, updated_at""",
            (request_id, payload.title, payload.description, payload.requester_name,
             payload.requester_email, payload.category, now, now),
        ).fetchone()
    return serialize_request(row)


@app.patch("/api/requests/{request_id}/status")
def update_status(request_id: uuid.UUID, payload: StatusUpdate):
    if payload.status not in {"open", "in_progress", "resolved", "closed"}:
        raise HTTPException(status_code=400, detail="Invalid status")
    with connection() as conn:
        row = conn.execute(
            """UPDATE service_requests SET status=%s, updated_at=%s WHERE id=%s
               RETURNING id, title, description, requester_name, requester_email, category, status, created_at, updated_at""",
            (payload.status, datetime.now(timezone.utc), request_id),
        ).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Request not found")
    return serialize_request(row)


@app.post("/api/requests/{request_id}/attachments", status_code=201)
def attach_local_file(request_id: uuid.UUID, file: UploadFile = File(...)):
    with connection() as conn:
        exists = conn.execute("SELECT 1 FROM service_requests WHERE id=%s", (request_id,)).fetchone()
    if not exists:
        raise HTTPException(status_code=404, detail="Request not found")
    attachment_id = uuid.uuid4()
    safe_name = os.path.basename(file.filename or "attachment.bin")
    now = datetime.now(timezone.utc)
    if STORAGE_MODE == "s3":
        if not S3_BUCKET:
            raise HTTPException(status_code=500, detail="S3_BUCKET is required when STORAGE_MODE=s3")
        object_key = f"{S3_PREFIX.rstrip('/')}/{request_id}/{attachment_id}-{safe_name}"
        try:
            s3 = boto3.client("s3", region_name=AWS_REGION)
            file.file.seek(0)
            s3.upload_fileobj(file.file, S3_BUCKET, object_key, ExtraArgs={"ContentType": file.content_type or "application/octet-stream"})
            with connection() as conn:
                conn.execute(
                    """INSERT INTO attachments (id, request_id, filename, content_type, storage_mode, object_key, created_at)
                       VALUES (%s, %s, %s, %s, 's3', %s, %s)""",
                    (attachment_id, request_id, safe_name, file.content_type, object_key, now),
                )
            url = s3.generate_presigned_url("get_object", Params={"Bucket": S3_BUCKET, "Key": object_key}, ExpiresIn=PRESIGN_TTL_SECONDS)
            return {"id": str(attachment_id), "filename": safe_name, "storage_mode": "s3", "object_key": object_key, "download_url": url}
        except Exception as exc:
            raise HTTPException(status_code=502, detail=f"S3 upload failed: {exc}")
    upload_root = "/data/uploads"
    os.makedirs(upload_root, exist_ok=True)
    local_path = os.path.join(upload_root, f"{attachment_id}-{safe_name}")
    with open(local_path, "wb") as destination:
        destination.write(file.file.read())
    with connection() as conn:
        conn.execute(
            """INSERT INTO attachments (id, request_id, filename, content_type, storage_mode, local_path, created_at)
               VALUES (%s, %s, %s, %s, 'local', %s, %s)""",
            (attachment_id, request_id, safe_name, file.content_type, local_path, now),
        )
    return {"id": str(attachment_id), "filename": safe_name, "storage_mode": "local"}


def serialize_request(row):
    keys = ["id", "title", "description", "requester_name", "requester_email", "category", "status", "created_at", "updated_at"]
    result = dict(zip(keys, row))
    result["id"] = str(result["id"])
    result["created_at"] = result["created_at"].isoformat()
    result["updated_at"] = result["updated_at"].isoformat()
    return result


@app.get("/", response_class=HTMLResponse)
def homepage():
    return """<!doctype html><html><head><meta charset='utf-8'><title>Campus File Desk</title>
    <style>body{font-family:system-ui;max-width:900px;margin:2rem auto;padding:0 1rem}input,textarea,select{display:block;width:100%;margin:.35rem 0 1rem;padding:.6rem}button{padding:.65rem 1rem}li{margin:.8rem 0;padding:.8rem;background:#f3f4f6}</style></head>
    <body><h1>Campus File Desk</h1><p>Campus service request workspace</p>
    <form id='request-form'><input id='title' placeholder='Title' required><textarea id='description' placeholder='Description' required></textarea><input id='name' placeholder='Requester name' required><input id='email' type='email' placeholder='Requester email' required><input id='category' placeholder='Category' required><button>Save request</button></form><h2>Saved requests</h2><button onclick='load()'>Refresh list</button><ul id='list'></ul>
    <script>async function load(){const r=await fetch('/api/requests');const xs=await r.json();document.querySelector('#list').innerHTML=xs.map(x=>`<li><b>${x.title}</b> — ${x.status}<br>${x.description}<br><small>${x.requester_name} · ${x.category} · ${x.created_at}</small></li>`).join('')}document.querySelector('#request-form').onsubmit=async e=>{e.preventDefault();const p={title:title.value,description:description.value,requester_name:name.value,requester_email:email.value,category:category.value};const r=await fetch('/api/requests',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(p)});if(!r.ok)alert(await r.text());e.target.reset();load()};load()</script></body></html>"""
