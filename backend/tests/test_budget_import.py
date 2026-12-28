"""Local regression tests for statement import, without a database connection."""
from contextlib import contextmanager
from pathlib import Path
import sqlite3
import sys
from unittest.mock import patch

import pytest
from fastapi import HTTPException

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import database
import main
import statement_parser


class LocalConnection:
    """Translate parameter binding and ANY(list) for the isolated SQLite fixture."""
    def __init__(self):
        self.conn = sqlite3.connect(":memory:")
        self.conn.row_factory = sqlite3.Row
        self.conn.executescript("""
            CREATE TABLE budget_categories(id INTEGER PRIMARY KEY, user_id INTEGER, name TEXT, emoji TEXT);
            CREATE TABLE budget_expenses(
                user_id INTEGER, date TEXT, amount INTEGER, amount_cents INTEGER, category_id INTEGER,
                note TEXT, merchant TEXT CHECK(merchant <> 'fail'), statement_ref TEXT,
                UNIQUE(user_id, statement_ref));
        """)

    def cursor(self):
        return self

    def execute(self, sql, params):
        if "=ANY(%s)" in sql:
            sql = sql.replace("=ANY(%s)", " IN (" + ",".join("?" for _ in params[1]) + ")")
            params = [params[0], *params[1]]
        self.cur = self.conn.execute(sql.replace("%s", "?"), params)
        self.rowcount = self.cur.rowcount

    def fetchall(self):
        return self.cur.fetchall()

    def fetchone(self):
        return self.cur.fetchone()

    def commit(self):
        self.conn.commit()

    @contextmanager
    def use(self):
        with self.conn:
            yield self


@pytest.fixture()
def local(monkeypatch):
    fixture = LocalConnection()
    monkeypatch.setattr(database, "_Conn", fixture.use)
    yield fixture.conn
    fixture.conn.close()


def item(n=1):
    return dict(date="2026-01-03", statement_ref=f"{n:064x}", amount=43.97, category="Test")


def test_import_saves_cents_per_user_and_keeps_distinct_equal_purchases(local):
    def save(user, *items):
        return main.import_expenses({"transactions": items and list(items)}, user)
    assert save(1, item(1), item(2), item(1)) == dict(saved=2, duplicates=1)
    assert save(1, item(1), item(2)) == dict(saved=0, duplicates=2)
    assert save(2, item(1)) == dict(saved=1, duplicates=0)
    assert local.execute("SELECT SUM(amount_cents) FROM budget_expenses WHERE user_id=1").fetchone()[0] == 8794
    assert local.execute("SELECT COUNT(*) FROM budget_categories").fetchone()[0] == 2


@pytest.mark.parametrize("bad", [dict(date="2026-11-31"), dict(amount=-1), dict(amount="NaN"),
                                 dict(amount=1.005), dict(statement_ref="")])
def test_bad_row_cancels_selection(local, bad):
    with pytest.raises(HTTPException) as error:
        main.import_expenses({"transactions": [item(), {**item(2), **bad}]}, 1)
    assert error.value.status_code == 422
    assert local.execute("SELECT COUNT(*) FROM budget_expenses").fetchone()[0] == 0


def test_database_failure_rolls_back_entire_selection(local):
    with pytest.raises(sqlite3.IntegrityError):
        database.import_budget_expenses(1, [item(1), {**item(2), "merchant": "fail"}])
    assert local.execute("SELECT COUNT(*) FROM budget_expenses").fetchone()[0] == 0
    assert local.execute("SELECT COUNT(*) FROM budget_categories").fetchone()[0] == 0


def test_statement_key_survives_rolling_window():
    def parse(text):
        with patch.object(statement_parser.pdfplumber, "open") as pdf:
            page = pdf.return_value.__enter__.return_value.page
            page.extract_text.return_value = text
            pdf.return_value.__enter__.return_value.pages = [page]
            return [x["statement_ref"] for x in statement_parser.parse_ozon_pdf(b"test")]

    pair = "03.01.2026 09:21:32 Магнит -43.50\n" * 2
    keys = parse(pair)
    assert len(set(keys)) == 2
    assert parse("04.01.2026 14:12:10 Магнит -72.01\n" + pair)[1:] == keys


def test_monthly_payments_are_opt_in():
    with patch.object(database, "budget_month_payments", return_value={"events": [], "expenses": []}) as new, \
         patch.object(database, "get_trips_for_month", return_value=[]) as old:
        assert main.get_budget_events(2026, 10, 7) == []
        assert main.get_budget_events(2026, 10, 7, True) == {"events": [], "expenses": []}
        with pytest.raises(HTTPException):
            main.get_budget_events(2026, 13, 7, True)
        old.assert_called_once_with(7, 2026, 10)
        new.assert_called_once_with(7, 2026, 10)
