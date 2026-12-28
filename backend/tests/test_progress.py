import sys
from pathlib import Path
from unittest.mock import MagicMock, patch

import pytest
from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import budget_cloud as cloud


@pytest.mark.parametrize("doc", [{"downloads": {}}, {"en": {"hello": {"meaning":"привет"}}},
                                  {"stars":{"game": 3}}, {"best":{"game": -1}},
                                  {"theme":{"id":"invalid"}}, {"private": {"token":"secret"}}])
def test_only_progress_fields(doc):
    with pytest.raises(HTTPException):
        cloud.validate_progress(doc)


def test_progress_is_token_bound_and_conflicts_are_reported():
    api = FastAPI()
    api.include_router(cloud.routes)
    client = TestClient(api)
    auth = {"Authorization": "Bearer " + "b" * 43}
    doc = {"academy": {"en": {"xp": 20}}, "stars": {"golf": True},
           "es": {"casa": {"word": "casa", "meaning": "дом", "missed": False}}}
    path = "/budget/cloud/progress"
    body = dict(revision=0, user=81, document=doc)
    with patch.object(cloud, "transaction", return_value=MagicMock()) as conn:
        cursor = conn.return_value.__enter__.return_value
        assert client.put(path, json=body).status_code == 401
        cursor.fetchone.side_effect = [{"user_id": 5}, {"user_id": 81}, None, {"user_id": 81}, {"revision":1}]
        assert client.put(path, headers=auth, json=body).status_code == 422
        assert client.put(path, headers=auth, json=body).status_code == 409
        assert client.put(path, headers=auth, json=body).json() == {"user":81,"revision":1}


def test_resource_changes_skip_reads_failed_writes_and_cloud():
    api = FastAPI()
    api.middleware("http")(cloud.observe_changes)
    @api.post("/tasks")
    def write():
        return {}
    @api.post("/trips")
    def failed():
        raise HTTPException(409)
    @api.put("/budget/cloud")
    def save():
        return {}
    client = TestClient(api)
    with patch.object(cloud, "mark_change") as change:
        client.post("/tasks?user_id=8")
        client.post("/trips?user_id=8")
        client.get("/tasks?user_id=8")
        client.put("/budget/cloud?user_id=8")
        change.assert_called_once_with(8, "tasks")
