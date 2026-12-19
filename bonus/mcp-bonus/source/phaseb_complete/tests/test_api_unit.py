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
