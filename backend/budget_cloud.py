"""Versioned account ledger. Never use the legacy query user_id for access."""
import hashlib
import json
import re
import secrets
from contextlib import contextmanager

from fastapi import APIRouter, Header, HTTPException
from fastapi.responses import JSONResponse, Response
from psycopg2.extras import Json

import database


routes = APIRouter(prefix="/budget/cloud")
MAX_BYTES = 5 * 1024 * 1024


@contextmanager
def transaction():
    connection = database._get_conn()
    try:
        with connection.cursor() as cursor:
            yield cursor
        connection.commit()
    except Exception:
        connection.rollback()
        raise
    finally:
        connection.close()


def install(cursor):
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS private_budgets (
            user_id integer PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
            revision bigint NOT NULL,
            document jsonb NOT NULL,
            updated_at timestamptz NOT NULL DEFAULT now()
        )
    """)
    cursor.execute("""
        CREATE TABLE IF NOT EXISTS budget_sessions (
            digest text PRIMARY KEY,
            user_id integer NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            expires_at timestamptz NOT NULL
        )
    """)


def init_schema():
    with transaction() as cursor:
        install(cursor)


def digest(token):
    return hashlib.sha256(token.encode('ascii')).hexdigest()


def start_session(user_id):
    token = secrets.token_urlsafe(32)
    with transaction() as cursor:
        cursor.execute("DELETE FROM budget_sessions WHERE expires_at <= now()")
        cursor.execute("""
            INSERT INTO budget_sessions(digest, user_id, expires_at)
            VALUES (%s, %s, now()+interval '90 days')
        """, (digest(token), user_id))
    return token


def identify(cursor, authorization):
    match = re.fullmatch(r"Bearer ([a-zA-Z0-9_-]{43})", authorization or "")
    if not match:
        raise HTTPException(401, "Войдите в аккаунт")
    token_id = digest(match.group(1))
    cursor.execute("SELECT user_id FROM budget_sessions WHERE digest=%s AND expires_at>now()", (token_id,))
    account = cursor.fetchone()
    if not account:
        raise HTTPException(401, "Войдите в аккаунт заново")
    return account["user_id"], token_id


def validate(document, uid):
    if not isinstance(document, dict) or set(document) != {
        "version", "user", "expenses", "travel", "trips", "review", "plans"
    } or document["version"] != 1 or document["user"] != uid:
        raise HTTPException(422, "Неверный формат данных бюджета")
    if len(json.dumps(document, ensure_ascii=False).encode("utf-8")) > MAX_BYTES:
        raise HTTPException(413, "Слишком большой бюджет")
    seen = set()
    trips = set()
    for group in ("trips", "expenses", "travel", "review"):
        if not isinstance(document[group], list):
            raise HTTPException(422, "Ожидается список")
        for row in document[group]:
            if not isinstance(row, dict):
                raise HTTPException(422, "Некорректная запись")
            if group == "review":
                if not all(isinstance(row.get(k), str) for k in ("label", "group", "date")) or not all(
                    type(row.get(k)) is int for k in ("page", "cents")
                ):
                    raise HTTPException(422, "Некорректная запись сверки")
                continue
            key = row.get("id")
            if type(key) is not int or not -1000000000 < key < 0 or key in seen:
                raise HTTPException(422, "Повтор или некорректный номер записи")
            seen.add(key)
            if group == "trips":
                trips.add(key)
            elif group == "travel" and (type(row.get("trip_id")) is not int or row["trip_id"] not in trips):
                raise HTTPException(422, "Поездка не найдена")
    if not isinstance(document["plans"], dict):
        raise HTTPException(422, "Неверный формат планов")
    for period, limits in document["plans"].items():
        if not re.fullmatch(r"\d{4}-(0[1-9]|1[012])", period) or not isinstance(limits, dict) or any(
            not re.fullmatch(r"[1-9]\d*(,[1-9]\d*)*", ids) or type(n) is not int or not 0 <= n <= 999999999
            for ids, n in limits.items()
        ):
            raise HTTPException(422, "Неверный формат лимитов")


def save(cursor, uid, revision, document):
    validate(document, uid)
    if revision == 0:
        cursor.execute("""
            INSERT INTO private_budgets(user_id, revision, document)
            VALUES (%s, 1, %s) ON CONFLICT (user_id) DO NOTHING RETURNING revision
        """, (uid, Json(document)))
    else:
        cursor.execute("""
            UPDATE private_budgets SET document=%s, revision=revision+1, updated_at=now()
            WHERE user_id=%s AND revision=%s RETURNING revision
        """, (Json(document), uid, revision))
    result = cursor.fetchone()
    if not result:
        raise HTTPException(409, "Бюджет изменился на другом устройстве")
    return result["revision"]


def private_json(value):
    return JSONResponse(value, headers={"Cache-Control": "private, no-store"})


@routes.get("")
def read_budget(authorization: str = Header(default="")):
    with transaction() as cur:
        uid, _ = identify(cur, authorization)
        cur.execute("SELECT revision, document FROM private_budgets WHERE user_id=%s", (uid,))
        result = cur.fetchone() or {"revision": 0, "document": None}
        return private_json({"user": uid, **result})


@routes.put("")
def write_budget(payload: dict, authorization: str = Header(default="")):
    with transaction() as cur:
        uid, _ = identify(cur, authorization)
        rev = payload.get("revision")
        if type(rev) is not int or rev < 0 or rev >= 2**63 - 1:
            raise HTTPException(422, "Некорректная версия")
        return private_json({"revision": save(cur, uid, rev, payload.get("document"))})


@routes.delete("/session")
def revoke_session(authorization: str = Header(default="")):
    with transaction() as cur:
        _, key = identify(cur, authorization)
        cur.execute("DELETE FROM budget_sessions WHERE digest=%s", (key,))
    return Response(status_code=204)
