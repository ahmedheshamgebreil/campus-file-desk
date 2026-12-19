"""Offline unit tests (no database needed): validation + serialization.
Run: pip install -r requirements-dev.txt && pytest -q"""
import datetime as dt
import uuid

import pytest
from pydantic import ValidationError

from app import main


def test_email_validation_rejects_garbage():
    with pytest.raises(ValidationError):
        main.RequestCreate(title="t", description="d", requester_name="n", requester_email="not-an-email", category="c")


def test_email_validation_accepts_valid():
    r = main.RequestCreate(title="t", description="d", requester_name="n", requester_email="a@b.edu", category="c")
    assert r.requester_email == "a@b.edu"


def test_serialize_request_makes_json_safe():
    now = dt.datetime.now(dt.timezone.utc)
    row = (uuid.uuid4(), "t", "d", "n", "a@b.edu", "c", "open", now, now)
    out = main.serialize_request(row)
    assert isinstance(out["id"], str) and out["created_at"] == now.isoformat()


def test_valid_statuses_match_proposal():
    assert main.VALID_STATUSES == {"open", "in_progress", "resolved", "closed"}


def test_homepage_does_not_use_innerhtml_for_user_data():
    assert "innerHTML" not in main.HOME_HTML


def test_homepage_javascript_is_syntactically_valid(tmp_path):
    """Regression: a stray newline inside a JS string once broke the whole page (buttons did nothing)."""
    import re
    import shutil
    import subprocess
    import pytest
    node = shutil.which("node")
    if not node:
        pytest.skip("node is not installed")
    js = re.search(r"<script>(.*?)</script>", main.HOME_HTML, re.S).group(1)
    f = tmp_path / "page.js"
    f.write_text(js, encoding="utf-8")
    res = subprocess.run([node, "--check", str(f)], capture_output=True, text=True)
    assert res.returncode == 0, res.stderr
