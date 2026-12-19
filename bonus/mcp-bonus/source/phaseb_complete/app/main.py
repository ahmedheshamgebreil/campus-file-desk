"""Campus File Desk API (FastAPI + PostgreSQL, attachments on EBS or S3)."""
import os
import re
import time
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timezone

import boto3
import psycopg
from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.responses import FileResponse, HTMLResponse
from pydantic import BaseModel, Field, field_validator

from app.agent import router as agent_router

DATABASE_URL = os.environ.get("DATABASE_URL", "postgresql+psycopg://campusdesk:campusdesk@db:5432/campusdesk")
# psycopg uses the plain PostgreSQL URL without SQLAlchemy's +psycopg suffix.
DB_URL = DATABASE_URL.replace("postgresql+psycopg://", "postgresql://")
STORAGE_MODE = os.environ.get("STORAGE_MODE", "local")
AWS_REGION = os.environ.get("AWS_REGION", "us-east-1")
S3_BUCKET = os.environ.get("S3_BUCKET", "")
S3_PREFIX = os.environ.get("S3_PREFIX", "campusdesk/")
PRESIGN_TTL_SECONDS = int(os.environ.get("PRESIGN_TTL_SECONDS", "300"))
MAX_UPLOAD_BYTES = int(os.environ.get("MAX_UPLOAD_MB", "10")) * 1024 * 1024
UPLOAD_ROOT = os.environ.get("UPLOAD_ROOT", "/data/uploads")
VALID_STATUSES = {"open", "in_progress", "resolved", "closed"}
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def connection():
    return psycopg.connect(DB_URL)


def init_db() -> None:
    with connection() as conn:
        conn.execute(
            """CREATE TABLE IF NOT EXISTS service_requests (
                id UUID PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL,
                requester_name TEXT NOT NULL, requester_email TEXT NOT NULL,
                category TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'open',
                created_at TIMESTAMPTZ NOT NULL, updated_at TIMESTAMPTZ NOT NULL)"""
        )
        conn.execute(
            """CREATE TABLE IF NOT EXISTS attachments (
                id UUID PRIMARY KEY,
                request_id UUID NOT NULL REFERENCES service_requests(id) ON DELETE CASCADE,
                filename TEXT NOT NULL, content_type TEXT, storage_mode TEXT NOT NULL,
                object_key TEXT, local_path TEXT, created_at TIMESTAMPTZ NOT NULL)"""
        )


@asynccontextmanager
async def lifespan(_: FastAPI):
    last_error = None
    for _attempt in range(30):  # the database may still be starting
        try:
            init_db()
            break
        except Exception as exc:  # noqa: BLE001
            last_error = exc
            time.sleep(2)
    else:
        raise RuntimeError(f"Database initialization failed: {last_error}")
    yield


app = FastAPI(title="Campus File Desk", version="0.3.0", lifespan=lifespan)
app.include_router(agent_router)


class RequestCreate(BaseModel):
    title: str = Field(min_length=1, max_length=160)
    description: str = Field(min_length=1, max_length=5000)
    requester_name: str = Field(min_length=1, max_length=120)
    requester_email: str = Field(min_length=3, max_length=240)
    category: str = Field(min_length=1, max_length=80)

    @field_validator("requester_email")
    @classmethod
    def check_email(cls, v: str) -> str:
        if not EMAIL_RE.match(v):
            raise ValueError("invalid email address")
        return v


class StatusUpdate(BaseModel):
    status: str


REQUEST_COLS = ["id", "title", "description", "requester_name", "requester_email",
                "category", "status", "created_at", "updated_at"]
REQUEST_SQL = ", ".join(REQUEST_COLS)


def serialize_request(row):
    result = dict(zip(REQUEST_COLS, row))
    result["id"] = str(result["id"])
    result["created_at"] = result["created_at"].isoformat()
    result["updated_at"] = result["updated_at"].isoformat()
    return result


def s3_client():
    # Credentials come from the EC2 instance profile (LabRole); none are embedded.
    return boto3.client("s3", region_name=AWS_REGION)


@app.get("/health")
def health():
    try:
        with connection() as conn:
            conn.execute("SELECT 1")
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=503, detail=f"database unavailable: {type(exc).__name__}")
    return {"status": "ok", "service": "campusdesk", "storage_mode": STORAGE_MODE}


@app.get("/api/requests")
def list_requests():
    with connection() as conn:
        rows = conn.execute(f"SELECT {REQUEST_SQL} FROM service_requests ORDER BY created_at DESC").fetchall()
    return [serialize_request(r) for r in rows]


@app.get("/api/requests/{request_id}")
def get_request(request_id: uuid.UUID):
    with connection() as conn:
        row = conn.execute(f"SELECT {REQUEST_SQL} FROM service_requests WHERE id=%s", (request_id,)).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Request not found")
    return serialize_request(row)


@app.post("/api/requests", status_code=201)
def create_request(payload: RequestCreate):
    request_id, now = uuid.uuid4(), datetime.now(timezone.utc)
    with connection() as conn:
        row = conn.execute(
            f"""INSERT INTO service_requests ({REQUEST_SQL})
                VALUES (%s,%s,%s,%s,%s,%s,'open',%s,%s) RETURNING {REQUEST_SQL}""",
            (request_id, payload.title, payload.description, payload.requester_name,
             payload.requester_email, payload.category, now, now),
        ).fetchone()
    return serialize_request(row)


@app.patch("/api/requests/{request_id}/status")
def update_status(request_id: uuid.UUID, payload: StatusUpdate):
    if payload.status not in VALID_STATUSES:
        raise HTTPException(status_code=400, detail="Invalid status")
    with connection() as conn:
        row = conn.execute(
            f"UPDATE service_requests SET status=%s, updated_at=%s WHERE id=%s RETURNING {REQUEST_SQL}",
            (payload.status, datetime.now(timezone.utc), request_id),
        ).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Request not found")
    return serialize_request(row)


@app.post("/api/requests/{request_id}/attachments", status_code=201)
def attach_file(request_id: uuid.UUID, file: UploadFile = File(...)):
    with connection() as conn:
        if not conn.execute("SELECT 1 FROM service_requests WHERE id=%s", (request_id,)).fetchone():
            raise HTTPException(status_code=404, detail="Request not found")
    data = file.file.read(MAX_UPLOAD_BYTES + 1)
    if len(data) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=413, detail=f"File exceeds {MAX_UPLOAD_BYTES // (1024 * 1024)} MB limit")
    attachment_id, now = uuid.uuid4(), datetime.now(timezone.utc)
    safe_name = os.path.basename(file.filename or "attachment.bin") or "attachment.bin"
    ctype = file.content_type or "application/octet-stream"

    if STORAGE_MODE == "s3":
        if not S3_BUCKET:
            raise HTTPException(status_code=500, detail="S3_BUCKET is required when STORAGE_MODE=s3")
        object_key = f"{S3_PREFIX.rstrip('/')}/{request_id}/{attachment_id}-{safe_name}"
        try:
            s3_client().put_object(Bucket=S3_BUCKET, Key=object_key, Body=data, ContentType=ctype)
        except Exception as exc:  # noqa: BLE001
            raise HTTPException(status_code=502, detail=f"S3 upload failed: {type(exc).__name__}")
        with connection() as conn:
            conn.execute(
                """INSERT INTO attachments (id, request_id, filename, content_type, storage_mode, object_key, created_at)
                   VALUES (%s,%s,%s,%s,'s3',%s,%s)""",
                (attachment_id, request_id, safe_name, ctype, object_key, now))
        return {"id": str(attachment_id), "filename": safe_name, "storage_mode": "s3"}

    os.makedirs(UPLOAD_ROOT, exist_ok=True)
    local_path = os.path.join(UPLOAD_ROOT, f"{attachment_id}-{safe_name}")
    with open(local_path, "wb") as dest:
        dest.write(data)
    with connection() as conn:
        conn.execute(
            """INSERT INTO attachments (id, request_id, filename, content_type, storage_mode, local_path, created_at)
               VALUES (%s,%s,%s,%s,'local',%s,%s)""",
            (attachment_id, request_id, safe_name, ctype, local_path, now))
    return {"id": str(attachment_id), "filename": safe_name, "storage_mode": "local"}


@app.get("/api/requests/{request_id}/attachments")
def list_attachments(request_id: uuid.UUID):
    with connection() as conn:
        rows = conn.execute(
            "SELECT id, filename, content_type, storage_mode, created_at FROM attachments "
            "WHERE request_id=%s ORDER BY created_at DESC", (request_id,)).fetchall()
    return [{"id": str(r[0]), "filename": r[1], "content_type": r[2],
             "storage_mode": r[3], "created_at": r[4].isoformat()} for r in rows]


@app.get("/api/attachments/{attachment_id}/download")
def download_attachment(attachment_id: uuid.UUID):
    """S3 mode: JSON with a short-lived presigned URL (bucket stays private).
    Local mode: streams the file from the EBS-backed uploads directory."""
    with connection() as conn:
        row = conn.execute(
            "SELECT filename, content_type, storage_mode, object_key, local_path FROM attachments WHERE id=%s",
            (attachment_id,)).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Attachment not found")
    filename, ctype, mode, object_key, local_path = row
    if mode == "s3":
        try:
            url = s3_client().generate_presigned_url(
                "get_object",
                Params={"Bucket": S3_BUCKET, "Key": object_key,
                        "ResponseContentDisposition": f'attachment; filename="{filename}"'},
                ExpiresIn=PRESIGN_TTL_SECONDS)
        except Exception as exc:  # noqa: BLE001
            raise HTTPException(status_code=502, detail=f"Presign failed: {type(exc).__name__}")
        return {"storage_mode": "s3", "download_url": url, "expires_in_seconds": PRESIGN_TTL_SECONDS}
    if not local_path or not os.path.isfile(local_path):
        raise HTTPException(status_code=404, detail="File missing on disk")
    return FileResponse(local_path, media_type=ctype or "application/octet-stream", filename=filename)


HOME_HTML = """<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Campus File Desk</title>
<style>body{font-family:system-ui;max-width:900px;margin:2rem auto;padding:0 1rem}
input,textarea,select{display:block;width:100%;box-sizing:border-box;margin:.35rem 0 1rem;padding:.6rem}
button{padding:.55rem .9rem;margin-right:.4rem}li{margin:.8rem 0;padding:.8rem;background:#f3f4f6;list-style:none}
.row{display:flex;gap:.5rem;align-items:center;flex-wrap:wrap;margin-top:.5rem}.row select,.row input{width:auto;margin:0}
small{color:#555}</style></head><body>
<h1>Campus File Desk</h1><p>Campus service request workspace</p><p id="health"><small>checking health…</small></p>
<form id="request-form"><input id="title" placeholder="Title" required>
<textarea id="description" placeholder="Description" required></textarea>
<input id="name" placeholder="Requester name" required>
<input id="email" type="email" placeholder="Requester email" required>
<input id="category" placeholder="Category" required><button>Save request</button></form>
<h2>AI assistant (MCP agent)</h2>
<p><small>Uses your MCP token, so it can only see what you are allowed to see. The token is kept in this page only.</small></p>
<input id="agent-token" type="password" placeholder="MCP token (Bearer)" autocomplete="off">
<textarea id="agent-msg" placeholder="e.g. Find my open laboratory requests and show details of the newest one"></textarea>
<button id="agent-run">Ask agent</button><pre id="agent-out" style="white-space:pre-wrap"></pre>
<h2>Saved requests</h2><button id="refresh">Refresh list</button><ul id="list" style="padding:0"></ul>
<script>
const $=s=>document.querySelector(s);
function el(tag,props={},...kids){const e=document.createElement(tag);Object.assign(e,props);
  kids.forEach(k=>e.append(k));return e}            // textContent only: no HTML injection
async function api(path,opts){const r=await fetch(path,opts);if(!r.ok)throw new Error(await r.text());return r.json()}
async function loadHealth(){try{const h=await api('/health');$('#health').textContent='Health: '+h.status+' · storage: '+h.storage_mode}
  catch(e){$('#health').textContent='Health: DOWN'}}
async function load(){
  const xs=await api('/api/requests');const ul=$('#list');ul.replaceChildren();
  for(const x of xs){
    const li=el('li');
    li.append(el('b',{textContent:x.title}),' — '+x.status,document.createElement('br'),
      x.description,document.createElement('br'),
      el('small',{textContent:`${x.requester_name} · ${x.category} · ${x.created_at}`}));
    const sel=el('select');['open','in_progress','resolved','closed'].forEach(s=>sel.append(new Option(s,s,false,s===x.status)));
    const setBtn=el('button',{textContent:'Update status'});
    setBtn.onclick=async()=>{await api(`/api/requests/${x.id}/status`,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({status:sel.value})});load()};
    const file=el('input',{type:'file'});const up=el('button',{textContent:'Attach'});
    up.onclick=async()=>{if(!file.files[0])return;const fd=new FormData();fd.append('file',file.files[0]);
      try{await api(`/api/requests/${x.id}/attachments`,{method:'POST',body:fd});load()}catch(e){alert(e.message)}};
    const row=el('div',{className:'row'});row.append(sel,setBtn,file,up);li.append(row);
    const atts=el('div',{className:'row'});li.append(atts);
    api(`/api/requests/${x.id}/attachments`).then(as=>as.forEach(a=>{
      const b=el('button',{textContent:'Open: '+a.filename});
      b.onclick=async()=>{const r=await fetch(`/api/attachments/${a.id}/download`);
        if((r.headers.get('content-type')||'').includes('json')){window.open((await r.json()).download_url,'_blank')}
        else{const u=URL.createObjectURL(await r.blob());window.open(u,'_blank')}};
      atts.append(b)}));
    ul.append(li)}}
$('#request-form').onsubmit=async e=>{e.preventDefault();
  try{await api('/api/requests',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({title:$('#title').value,description:$('#description').value,requester_name:$('#name').value,
    requester_email:$('#email').value,category:$('#category').value})});e.target.reset();load()}catch(err){alert(err.message)}};
$('#agent-run').onclick=async()=>{const out=$('#agent-out');out.textContent='Thinking…';
  try{const r=await api('/api/agent',{method:'POST',headers:{'Content-Type':'application/json','Authorization':'Bearer '+$('#agent-token').value},
    body:JSON.stringify({message:$('#agent-msg').value})});
    out.textContent=r.answer+'\\n\\nTools discovered: '+r.tools_discovered.join(', ')+'\\n'+
      r.steps.map((s,i)=>`${i+1}. ${s.tool}(${JSON.stringify(s.arguments)}) -> ${s.ok?'ok':'error'}`).join('\\n');load()}
  catch(e){out.textContent='Error: '+e.message}};
$('#refresh').onclick=load;loadHealth();load();
</script></body></html>"""


@app.get("/", response_class=HTMLResponse)
def homepage():
    return HOME_HTML
