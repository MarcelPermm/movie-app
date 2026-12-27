import sys
from pathlib import Path
import unittest
from unittest.mock import MagicMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient
import budget_cloud as cloud


class BudgetCloudTests(unittest.TestCase):
    def setUp(self):
        self.document = dict(user=71, version=1, expenses=[dict(id=-1)], trips=[dict(id=-2)],
                             travel=[dict(id=-3, trip_id=-2)], review=[], plans={"2027-02": {"3,5": 83}})
        app = FastAPI()
        app.include_router(cloud.routes)
        self.client = TestClient(app)
        self.auth = {"Authorization": "Bearer " + "x" * 43}

    def test_reject_invalid_data(self):
        cloud.validate(self.document, 71)
        for patch_data in [dict(user=5), dict(travel=[dict(id=-3, trip_id=-7)]),
                           dict(trips=[dict(id=-1)]), dict(plans={"2027-13": {"2": 3}}),
                           dict(plans={"2027-01": {"2": -1}}), dict(review=[{}]), dict(expenses=[dict(id=2)])]:
            with self.subTest(patch_data=patch_data), self.assertRaises(HTTPException):
                cloud.validate({**self.document, **patch_data}, 71)

    def test_session_required_and_query_cannot_change_owner(self):
        db = MagicMock()
        with patch.object(cloud, 'transaction', return_value=db):
            self.assertEqual(self.client.get('/budget/cloud?user_id=71').status_code, 401)
            db.__enter__.return_value.fetchone.side_effect = [None, {"user_id": 71}, None]
            self.assertEqual(self.client.get('/budget/cloud', headers=self.auth).status_code, 401)
            response = self.client.get('/budget/cloud?user_id=82', headers=self.auth)
            self.assertEqual(response.json(), {"user": 71, "revision": 0, "document": None})
            self.assertIn('no-store', response.headers['cache-control'])
            self.assertEqual(db.__enter__.return_value.execute.call_args.args[1], (71,))

    def test_revision_conflict_and_wrong_user(self):
        db = MagicMock()
        with patch.object(cloud, 'transaction', return_value=db):
            db.__enter__.return_value.fetchone.side_effect = [{"user_id": 71}, None, {"user_id": 72}]
            payload = dict(revision=1, document=self.document)
            self.assertEqual(self.client.put('/budget/cloud', headers=self.auth, json=payload).status_code, 409)
            self.assertEqual(self.client.put('/budget/cloud', headers=self.auth, json=payload).status_code, 422)
