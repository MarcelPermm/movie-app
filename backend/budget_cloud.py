"""Versioned account ledger. Never use the legacy query user_id for access."""
import hashlib
import json
import re
import secrets
from contextlib import contextmanager

from fastapi import APIRouter, Header, HTTPException, Request
from starlette.concurrency import run_in_threadpool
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
        CREATE TABLE IF NOT EXISTS account_progress (
            user_id integer PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
            revision bigint NOT NULL DEFAULT 0,
            document jsonb,
            changes jsonb NOT NULL DEFAULT '{}'::jsonb
        )
    """)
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
            WHERE user_id=%s AND revision=%s
              AND NOT EXISTS (
                SELECT 1 FROM jsonb_array_elements(document->'review') WITH ORDINALITY AS r(item, pos)
                WHERE item ? 'decision' AND NOT COALESCE((%s::jsonb->((pos-1)::int)) ? 'decision', false)
              ) RETURNING revision
        """, (Json(document), uid, revision, Json(document['review'])))
    result = cursor.fetchone()
    if not result:
        raise HTTPException(409, "Бюджет изменился на другом устройстве")
    return result["revision"]


def private_json(value):
    return JSONResponse(value, headers={"Cache-Control": "private, no-store"})


# The existing resource endpoints own their own tables. A change counter lets
# other running clients refresh only the relevant repositories.
_groups = {
    'cinema': ('watched', 'watchlist', 'dismiss', 'dismissed', 'favorite-actors', 'tv'),
    'books': ('books',), 'tasks': ('tasks',), 'goals': ('goals',),
    'notes': ('notebook',), 'money': ('trips', 'trip-expenses', 'budget'),
    'wishlist': ('wishlist', 'friends'),
}


def mark_change(uid, group):
    with transaction() as cur:
        cur.execute("""
            INSERT INTO account_progress (user_id, changes)
            VALUES (%s, jsonb_build_object(%s::text, 1))
            ON CONFLICT (user_id) DO UPDATE SET changes =
              jsonb_set(account_progress.changes, ARRAY[%s::text],
                to_jsonb(COALESCE((account_progress.changes->>%s)::bigint, 0) + 1))
        """, (uid, group, group, group))


async def observe_changes(request: Request, call_next):
    result = await call_next(request)
    path = request.url.path
    # Flutter uses stable filenames even for a new release. Let browsers
    # revalidate the shell and manifests with ETag instead of mixing versions.
    if request.method in {"GET", "HEAD"} and (path in {
        "/monkey/", "/monkey/index.html", "/monkey/flutter_bootstrap.js",
        "/monkey/main.dart.js", "/monkey/assets/AssetManifest.bin.json",
        "/monkey/assets/AssetManifest.bin", "/monkey/assets/FontManifest.json",
        "/monkey/version.json", "/monkey/flutter.js",
    } or (path.startswith("/monkey/assets/assets/atlas/") and path.endswith(".webp"))):
        result.headers["Cache-Control"] = "no-cache"
    if (request.method not in {'PUT', 'POST', 'PATCH', 'DELETE'} or result.status_code >= 300
            or path.startswith(('/budget/cloud', '/budget/parse-statement'))):
        return result
    group = next((k for k, paths in _groups.items() if path.split('/')[1] in paths), None)
    uid = request.query_params.get('user_id', '')
    if group and uid.isdigit() and len(uid) <= 10:
        try:
            await run_in_threadpool(mark_change, int(uid), group)
        except Exception:
            # The write is already committed. Never cause a duplicate POST.
            import logging
            logging.getLogger(__name__).warning("Could not invalidate %s caches", group)
    return result


EXTRA_PROGRESS = {'reading', 'practice', 'organizer'}


def validate_progress(doc):
    if not isinstance(doc, dict) or not set(doc).issubset(
        {'academy', 'en', 'es', 'stars', 'daily', 'best', 'theme'} | EXTRA_PROGRESS
    ) or not all(isinstance(v,dict) for v in doc.values()):
        raise HTTPException(422, "Некорректные данные прогресса")
    if len(json.dumps(doc, ensure_ascii=False).encode('utf8')) > MAX_BYTES:
        raise HTTPException(413, "Слишком большой объём данных")
    organizer = doc.get("organizer", {})
    diary, atlas = organizer.get("diaryV6", {}), organizer.get("atlasV6", {})
    if not isinstance(diary, dict) or any(not isinstance(entry, dict) for entry in diary.values()):
        raise HTTPException(422, "Некорректные записи дневника")
    if not isinstance(atlas, dict) or set(atlas) - {"en", "es"}:
        raise HTTPException(422, "Некорректный языковой курс")
    for course in atlas.values():
        if not isinstance(course, dict):
            raise HTTPException(422, "Некорректный языковой курс")
        for key in ("records", "books", "custom", "days", "sets"):
            rows = course.get(key, {})
            if not isinstance(rows, dict) or any(not isinstance(row, dict) for row in rows.values()):
                raise HTTPException(422, "Некорректные данные курса")
    for lang in ('en','es'):
        for key, word in doc.get(lang, {}).items():
            if (not isinstance(word, dict) or not isinstance(word.get('word'),str)
                    or not isinstance(word.get('meaning'),str) or word['word'] != key
                    or not isinstance(word.get('missed'),bool)
                    or set(word) != {'word','meaning','missed'}):
                raise HTTPException(422, "Некорректная запись словаря")
    if any(type(v) is not int or v < 0 for v in doc.get('best',{}).values()):
        raise HTTPException(422, "Некорректный рекорд")
    if any(v is not True for v in doc.get('stars',{}).values()):
        raise HTTPException(422, "Некорректное избранное")
    if 'theme' in doc and (set(doc['theme']) != {'id'} or doc['theme']['id'] not in ('glass','bento','paper','classic')):
        raise HTTPException(422, "Некорректная тема")


@routes.put("/progress")
def write_progress(payload: dict, authorization: str = Header(default="")):
    with transaction() as cur:
        uid, _ = identify(cur, authorization)
        rev, doc = payload.get("revision"), payload.get("document")
        if payload.get('user') != uid or type(rev) is not int or not 0 <= rev < 2**63-1:
            raise HTTPException(422, "Неверная версия или аккаунт")
        validate_progress(doc)
        if rev == 0:
            cur.execute("INSERT INTO account_progress (user_id) VALUES (%s) ON CONFLICT DO NOTHING", (uid,))
        # Older clients only know the original progress keys.
        cur.execute("""UPDATE account_progress SET revision=revision+1,
                   document=(CASE WHEN %s THEN '{}'::jsonb ELSE COALESCE(document, '{}'::jsonb)
                      - ARRAY['academy','en','es','stars','daily','best','theme']::text[] END) || %s::jsonb
                   WHERE user_id=%s AND revision=%s RETURNING revision""",
                    (payload.get('extended') is True, Json(doc), uid, rev))
        row = cur.fetchone()
        if row is None:
            raise HTTPException(409, "Прогресс изменён на другом устройстве")
        return private_json(dict(user=uid, revision=row['revision']))


@routes.get("")
def read_budget(authorization: str = Header(default=""), include_progress: bool = False,
                known_budget: int = -1, known_progress: int = -1, extended: bool = False):
    with transaction() as cur:
        uid, _ = identify(cur, authorization)
        if include_progress:
            cur.execute("""
                SELECT COALESCE(b.revision,0) AS revision,
                  CASE WHEN b.revision<>%s THEN b.document END AS document,
                  COALESCE(p.revision,0) AS progress_revision,
                  CASE WHEN p.revision<>%s THEN p.document END AS progress,
                  COALESCE(p.changes,'{}'::jsonb) AS changes
                FROM (SELECT %s::integer AS user_id) u
                LEFT JOIN private_budgets b USING(user_id)
                LEFT JOIN account_progress p USING(user_id)
            """, (known_budget,known_progress,uid))
            result = dict(user=uid, **cur.fetchone())
            if not extended and result.get('progress'):
                result['progress'] = {k: v for k, v in result['progress'].items() if k not in EXTRA_PROGRESS}
            return private_json(result)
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
