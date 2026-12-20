"""Azure Blob mode, tested without Azure or a database (fakes for the blob client and the DB connection)."""
import base64
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from urllib.parse import parse_qs, urlparse

from fastapi.testclient import TestClient

import app.main as m

ACCOUNT, REQ_ID = "stcampusdesk", "11111111-1111-1111-1111-111111111111"


class FakeKey:
    pass


def fake_delegation_key(start, expiry):
    from azure.storage.blob import UserDelegationKey
    k = UserDelegationKey()
    k.signed_oid, k.signed_tid = "oid", "tid"
    k.signed_start, k.signed_expiry = start.strftime("%Y-%m-%dT%H:%M:%SZ"), expiry.strftime("%Y-%m-%dT%H:%M:%SZ")
    k.signed_service, k.signed_version = "b", "2023-11-03"
    k.value = base64.b64encode(b"k" * 32).decode()
    return k


class FakeService:
    def __init__(self):
        self.uploaded = {}

    def get_blob_client(self, container, key):
        outer = self

        class C:
            def upload_blob(self, data, overwrite, content_settings):
                outer.uploaded[(container, key)] = (bytes(data), content_settings.content_type)
        return C()

    def get_user_delegation_key(self, start, expiry):
        return fake_delegation_key(start, expiry)


class FakeConn:
    def __init__(self):
        self.sql = []

    def execute(self, sql, params=()):
        self.sql.append(sql)

        class R:
            def fetchone(self_inner):
                return (1,)
        return R()


def setup(monkeypatch):
    conn, svc = FakeConn(), FakeService()

    @contextmanager
    def fake_connection():
        yield conn
    monkeypatch.setattr(m, "connection", fake_connection)
    monkeypatch.setattr(m, "blob_service", lambda: svc)
    monkeypatch.setattr(m, "STORAGE_MODE", "azure_blob")
    monkeypatch.setattr(m, "AZURE_STORAGE_ACCOUNT", ACCOUNT)
    return conn, svc


def test_sas_url_is_read_only_https_and_short_lived(monkeypatch):
    monkeypatch.setattr(m, "AZURE_STORAGE_ACCOUNT", ACCOUNT)
    url = m.blob_read_url(FakeService(), "campusdesk/r/a-file.txt", "file.txt")
    u = urlparse(url)
    q = parse_qs(u.query)
    assert u.scheme == "https" and u.netloc == f"{ACCOUNT}.blob.core.windows.net"
    assert q["sp"] == ["r"] and q["spr"] == ["https"] and "sig" in q
    exp = datetime.strptime(q["se"][0], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    assert exp - datetime.now(timezone.utc) <= timedelta(seconds=m.PRESIGN_TTL_SECONDS + 5)


def test_upload_goes_to_blob_with_sas_and_records_azure_blob_mode(monkeypatch):
    conn, svc = setup(monkeypatch)
    r = TestClient(m.app).post(f"/api/requests/{REQ_ID}/attachments", files={"file": ("../evil name.txt", b"hello", "text/plain")})
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["storage_mode"] == "azure_blob" and body["filename"] == "evil name.txt"
    assert body["download_url"].startswith(f"https://{ACCOUNT}.blob.core.windows.net/uploads/")
    (container, key), (data, ctype) = next(iter(svc.uploaded.items()))
    assert container == "uploads" and data == b"hello" and ctype == "text/plain" and REQ_ID in key
    assert any("azure_blob" in s for s in conn.sql)


def test_upload_limit_still_applies(monkeypatch):
    setup(monkeypatch)
    monkeypatch.setattr(m, "MAX_UPLOAD_BYTES", 4)
    r = TestClient(m.app).post(f"/api/requests/{REQ_ID}/attachments", files={"file": ("a.txt", b"12345", "text/plain")})
    assert r.status_code == 413


def test_missing_account_name_is_a_clear_error(monkeypatch):
    setup(monkeypatch)
    monkeypatch.setattr(m, "AZURE_STORAGE_ACCOUNT", "")
    r = TestClient(m.app).post(f"/api/requests/{REQ_ID}/attachments", files={"file": ("a.txt", b"x", "text/plain")})
    assert r.status_code == 500 and "AZURE_STORAGE_ACCOUNT" in r.json()["detail"]
