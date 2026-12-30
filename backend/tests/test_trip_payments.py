"""Exercise trip payment retries with an isolated SQL store."""
import sqlite3
import sys
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import database


class TripFixture:
    def __init__(self):
        self.conn = sqlite3.connect(":memory:")
        self.conn.row_factory = sqlite3.Row
        self.conn.executescript("""
            CREATE TABLE trips (user_id, id INTEGER PRIMARY KEY, parent_id, start_date, end_date, name,
                emoji, planned_total, event_type, subtitle, client_ref, UNIQUE (user_id,client_ref));
            INSERT INTO trips (user_id, id, parent_id, start_date, end_date) VALUES (88,7,NULL,'2026-01-03','2026-01-06');
            CREATE TABLE trip_expenses (
                id INTEGER PRIMARY KEY, user_id, trip_id, date, amount, planned_amount, category,
                note, emoji, city, planned_max, subcategory, day, client_ref,
                UNIQUE (user_id,trip_id,client_ref));
        """)

    def cursor(self):
        return self

    def execute(self, sql, args):
        if "json_agg" in sql:
            # Keep the actual monthly CTEs but use SQLite results instead of json_agg.
            query = sql.split("SELECT COALESCE((SELECT json_agg")[0].replace("%s", "?")
            self.result = {key: [dict(row) for row in self.conn.execute(
                query + "SELECT * FROM " + source, tuple(str(v) if hasattr(v, 'isoformat') else v for v in args))]
                for key, source in [('events', 'included'), ('expenses', 'paid')]}
        else:
            self.result = self.conn.execute(sql.replace('%s', '?'), args).fetchone()

    def fetchone(self):
        return self.result

    def commit(self):
        self.conn.commit()

    def close(self):
        pass


def test_refund_retries_old_clients_and_events_outside_payment_dates():
    fixture = TripFixture()
    with patch.object(database, '_get_conn', return_value=fixture), patch.object(database, '_Conn') as mock:
        mock.return_value.__enter__.return_value = fixture
        for _ in range(2):
            assert database.add_trip(88, 'City', client_ref='trip-retry')['id'] == 8
        for i, amount in enumerate([5000, 600, 900, -200, 0]):
            day = '2026-01-01' if not i else '2026-01-05'
            args = (7, 88, day, amount)
            original = database.add_trip_expense(*args, client_ref=str(i))
            retried = database.add_trip_expense(*args, client_ref=str(i))
            assert original['id'] == retried['id']
        other = database.add_trip_expense(7, 89, '2026-01-05', 100, client_ref='1')
        assert other['user_id'] == 89
        month = database.budget_month_payments(88, 2026, 1)
        assert len(month['expenses']) == 4
        assert month['events'][0]['actual_total'] == sum(e['amount'] for e in month['expenses']) == 6300
        for _ in range(2):
            database.add_trip_expense(7, 88, '2026-02-01', -250)
        february = database.budget_month_payments(88, 2026, 2)
        assert len(february['expenses']) == 2
        assert february['events'][0]['actual_total'] == -500
    fixture.conn.close()
