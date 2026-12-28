from pathlib import Path
import sys
from unittest.mock import MagicMock, patch

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import budget_cloud as cloud
import database


def test_extended_profiles_are_explicit_and_legacy_reads_hide_the_new_sections():
    app = FastAPI()
    app.include_router(cloud.routes)
    client = TestClient(app)
    auth = {"Authorization": "Bearer " + "a"*43}
    doc = {"reading": {"42": {"page": 12}}, "organizer": {"pins": ["Кино", "Книги"]},
           "practice": {"recent": ["reflex"]}, "best": {"reflex": 220}}
    cloud.validate_progress(doc)
    with patch.object(cloud, 'transaction', return_value=MagicMock()) as tx:
        cursor = tx.return_value.__enter__.return_value
        cursor.fetchone.side_effect = [{"user_id": 55}, {"progress": doc},
                                       {"user_id": 55}, {"progress": doc}]
        endpoint = "/budget/cloud?include_progress=true"
        assert client.get(endpoint, headers=auth).json()["progress"] == {"best": doc["best"]}
        assert client.get(endpoint+"&extended=true", headers=auth).json()["progress"] == doc


@pytest.mark.parametrize("recurs", [None, "daily", "weekly:0,2"])
def test_move_one_occurrence(recurs):
    conn = MagicMock()
    cursor = conn.cursor.return_value
    with patch.object(database, "_get_conn", return_value=conn):
        cursor.fetchone.side_effect = [{"recurrence": recurs}] + ([{"task_id": 7}] if recurs else []) + [{"id": 12}]
        assert database.move_task(7, 44, "2026-12-28", "2026-12-29") == {"id": 12}
        conn.commit.assert_called_once()
        assert cursor.execute.call_args_list[0].args[1] == (7, 44)
        sql = cursor.execute.call_args.args[0]
        assert ("INSERT INTO tasks" if recurs else "UPDATE tasks") in sql
        conn.close.assert_called_once()


@pytest.mark.parametrize("rows", [[None], [{"recurrence": "weekly:1"}],
                                  [{"recurrence": "daily"}, None], [{"recurrence": None}, None]])
def test_denied_or_repeated_move_rolls_back(rows):
    conn = MagicMock()
    with patch.object(database, "_get_conn", return_value=conn):
        conn.cursor.return_value.fetchone.side_effect = rows
        with pytest.raises(ValueError):
            database.move_task(7, 44, "2026-12-28", "2026-12-29")
        conn.rollback.assert_called_once()
        conn.commit.assert_not_called()
