import os
import re
import asyncio
import httpx
import random
import string
from fastapi import FastAPI, HTTPException, UploadFile, Body, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel
from typing import Optional
from dotenv import load_dotenv
from passlib.context import CryptContext

import database
import budget_cloud
import recommender
import imdb_loader
import wrapped

load_dotenv()

TMDB_API_KEY      = os.getenv("TMDB_API_KEY")
TMDB_BASE         = "https://api.themoviedb.org/3"
GOOGLE_BOOKS_API_KEY = os.getenv("GOOGLE_BOOKS_API_KEY")
GOOGLE_BOOKS_BASE = "https://www.googleapis.com/books/v1"


# ─── ИИ: несколько провайдеров по очереди ────────────────────────────────────
#
# Все провайдеры ниже понимают формат OpenAI, поэтому отличаются только
# адресом, ключом и моделью. Пробуем их по очереди: если один просит оплату
# (402), перегружен (429) или лежит — берём следующий. Ключи — в .env / Render.
# Порядок можно задать переменной AI_PROVIDERS, например "groq,gemini".

AI_PROVIDERS = {
    "groq": {
        "key": "GROQ_API_KEY",
        "base_url": "https://api.groq.com/openai/v1",
        "model": os.getenv("GROQ_MODEL", "openai/gpt-oss-120b"),
    },
    "gemini": {
        "key": "GEMINI_API_KEY",
        "base_url": "https://generativelanguage.googleapis.com/v1beta/openai/",
        "model": os.getenv("GEMINI_MODEL", "gemini-flash-latest"),
    },
    "openrouter": {
        "key": "OPENROUTER_API_KEY",
        "base_url": "https://openrouter.ai/api/v1",
        "model": os.getenv("OPENROUTER_MODEL", "openai/gpt-oss-120b:free"),
    },
    # Китайские: GLM Flash у Zhipu бесплатный, у SiliconFlow есть бесплатные
    # модели, DeepSeek платный, но очень дешёвый.
    "zhipu": {
        "key": "ZHIPU_API_KEY",
        "base_url": os.getenv("ZHIPU_BASE_URL", "https://api.z.ai/api/paas/v4/"),
        "model": os.getenv("ZHIPU_MODEL", "glm-4.5-flash"),
    },
    "siliconflow": {
        "key": "SILICONFLOW_API_KEY",
        "base_url": os.getenv("SILICONFLOW_BASE_URL", "https://api.siliconflow.com/v1"),
        "model": os.getenv("SILICONFLOW_MODEL", "Qwen/Qwen3-8B"),
    },
    "deepseek": {
        "key": "DEEPSEEK_API_KEY",
        "base_url": "https://api.deepseek.com",
        "model": os.getenv("DEEPSEEK_MODEL", "deepseek-chat"),
    },
    "cerebras": {
        "key": "CEREBRAS_API_KEY",
        "base_url": "https://api.cerebras.ai/v1",
        "model": os.getenv("CEREBRAS_MODEL", "gpt-oss-120b"),
    },
}


class AIUnavailable(Exception):
    """Ни один провайдер не ответил. status — что отдать клиенту."""

    def __init__(self, message: str, status: int = 503):
        super().__init__(message)
        self.status = status


def _ai_chain() -> list:
    order = os.getenv(
        "AI_PROVIDERS", "groq,gemini,zhipu,siliconflow,openrouter,deepseek,cerebras"
    )
    chain = []
    for name in [x.strip() for x in order.split(",") if x.strip()]:
        cfg = AI_PROVIDERS.get(name)
        if cfg and os.getenv(cfg["key"]):
            chain.append((name, cfg))
    return chain


def ai_configured() -> bool:
    return bool(_ai_chain())


async def ai_complete(prompt: str, max_tokens: int = 2500, temperature: float = 0.7) -> str:
    """Текст ответа модели. Перебирает провайдеров, пока кто-то не ответит."""
    from openai import AsyncOpenAI

    chain = _ai_chain()
    if not chain:
        raise AIUnavailable(
            "AI не настроен: добавь GROQ_API_KEY, GEMINI_API_KEY или ZHIPU_API_KEY в переменные окружения"
        )

    errors = []
    only_busy = True
    for name, cfg in chain:
        client = AsyncOpenAI(api_key=os.getenv(cfg["key"]), base_url=cfg["base_url"], timeout=60)
        try:
            response = await client.chat.completions.create(
                model=cfg["model"],
                messages=[{"role": "user", "content": prompt}],
                # Думающие модели (gpt-oss) тратят часть лимита на рассуждения —
                # с маленьким лимитом ответ приходит пустым.
                max_tokens=max(max_tokens, 2000),
                temperature=temperature,
            )
            text = (response.choices[0].message.content or "").strip()
            if text:
                return text
            errors.append(f"{name}: пустой ответ")
            only_busy = False
        except Exception as e:
            msg = str(e)
            print(f"⚠️  AI {name} не ответил: {msg[:200]}")
            errors.append(f"{name}: {msg[:120]}")
            if not ("429" in msg or "too_many_requests" in msg or "queue_exceeded" in msg
                    or "rate_limit" in msg):
                only_busy = False
        finally:
            await client.close()

    if only_busy:
        raise AIUnavailable("AI сейчас перегружен — подожди минуту и попробуй снова 🙏", 429)
    raise AIUnavailable("Ошибка AI: " + " | ".join(errors))


app = FastAPI(title="Movie Recommender API")
app.include_router(budget_cloud.routes)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

# Общий HTTP-клиент с переиспользуемым пулом соединений (избегаем нового
# TCP/TLS-хендшейка на каждый запрос к TMDB/Kodik/Google Books).
http_client: httpx.AsyncClient | None = None

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

# ─── WebSocket-менеджер шахмат ────────────────────────────────────────────────
class ChessConnectionManager:
    def __init__(self):
        self.rooms: dict[str, list] = {}

    async def connect(self, ws: WebSocket, code: str):
        await ws.accept()
        self.rooms.setdefault(code, []).append(ws)

    def disconnect(self, ws: WebSocket, code: str):
        room = self.rooms.get(code, [])
        try:
            room.remove(ws)
        except ValueError:
            pass

    async def broadcast(self, code: str, data: dict):
        for ws in list(self.rooms.get(code, [])):
            try:
                await ws.send_json(data)
            except Exception:
                self.disconnect(ws, code)

    async def send_to(self, ws: WebSocket, data: dict):
        try:
            await ws.send_json(data)
        except Exception:
            pass

chess_manager = ChessConnectionManager()

# ─── WebSocket-менеджер бильярда ───────────────────────────────────────────────
class BilliardsConnectionManager:
    def __init__(self):
        self.rooms: dict[str, list] = {}

    async def connect(self, ws: WebSocket, code: str):
        await ws.accept()
        self.rooms.setdefault(code, []).append(ws)

    def disconnect(self, ws: WebSocket, code: str):
        room = self.rooms.get(code, [])
        try:
            room.remove(ws)
        except ValueError:
            pass

    async def broadcast(self, code: str, data: dict):
        for ws in list(self.rooms.get(code, [])):
            try:
                await ws.send_json(data)
            except Exception:
                self.disconnect(ws, code)

    async def send_to(self, ws: WebSocket, data: dict):
        try:
            await ws.send_json(data)
        except Exception:
            pass

billiards_manager = BilliardsConnectionManager()

STUDIOS = [
    {"id": 2,    "name": "Walt Disney Pictures"},
    {"id": 3,    "name": "Pixar"},
    {"id": 420,  "name": "Marvel Studios"},
    {"id": 174,  "name": "Warner Bros."},
    {"id": 4,    "name": "Paramount Pictures"},
    {"id": 33,   "name": "Universal Pictures"},
    {"id": 5,    "name": "Columbia Pictures"},
    {"id": 21,   "name": "Metro-Goldwyn-Mayer"},
    {"id": 25,   "name": "20th Century Fox"},
    {"id": 923,  "name": "Legendary Pictures"},
    {"id": 7505, "name": "DC Studios"},
    {"id": 521,  "name": "DreamWorks Animation"},
    {"id": 6704, "name": "DreamWorks Pictures"},
    {"id": 1632, "name": "Lionsgate"},
    {"id": 315,  "name": "A24"},
    {"id": 9168, "name": "Bad Robot"},
]

TV_NETWORKS = [
    {"id": 213,  "name": "Netflix"},
    {"id": 49,   "name": "HBO"},
    {"id": 1024, "name": "Amazon Prime"},
    {"id": 2552, "name": "Apple TV+"},
    {"id": 453,  "name": "Hulu"},
    {"id": 2739, "name": "Disney+"},
    {"id": 67,   "name": "Showtime"},
    {"id": 88,   "name": "FX"},
    {"id": 174,  "name": "AMC"},
    {"id": 4,    "name": "BBC"},
    {"id": 6,    "name": "NBC"},
    {"id": 16,   "name": "CBS"},
    {"id": 2,    "name": "ABC"},
    {"id": 19,   "name": "FOX"},
    {"id": 43,   "name": "Cartoon Network"},
    {"id": 77,   "name": "Paramount+"},
]


@app.on_event("startup")
async def startup():
    global http_client
    http_client = httpx.AsyncClient(timeout=15, limits=httpx.Limits(max_keepalive_connections=20, max_connections=100))
    database.init_db()
    budget_cloud.init_schema()
    database.init_imdb_map_table()
    database.init_books_tables()
    database.init_tasks_table()
    database.init_lists_tables()
    database.init_notes_table()
    database.init_budget_tables()
    database.init_trips_tables()
    database.init_goals_table()
    database.init_wishlist_tables()
    database.init_tv_tables()
    database.init_tv_follows_table()
    try:
        database.init_chess_tables()
        print("✅ Шахматные таблицы готовы")
    except Exception as e:
        print(f"⚠️  init_chess_tables: {e}")
    try:
        database.init_durak_tables()
        print("✅ Таблицы Дурака готовы")
    except Exception as e:
        print(f"⚠️  init_durak_tables: {e}")
    try:
        database.init_uno_tables()
        database.init_game101_tables()
        print("✅ Таблицы UNO/101 готовы")
    except Exception as e:
        print(f"⚠️  init_chess_tables error: {e}")
    try:
        database.init_billiards_table()
        print("✅ Таблица Бильярда готова")
    except Exception as e:
        print(f"⚠️  init_billiards_table: {e}")
    print("✅ База данных готова")
    if not TMDB_API_KEY:
        print("⚠️  TMDB_API_KEY не найден!")
    try:
        imdb_loader.init_imdb_tables()
        if imdb_loader.needs_update():
            print("📥 Запускаем загрузку IMDb ratings в фоне (~8MB)...")
            asyncio.create_task(imdb_loader.download_and_load())
        else:
            last = imdb_loader.get_last_update()
            ts = last.strftime('%d.%m.%Y') if last else "неизвестно"
            print(f"✅ IMDb данные актуальны (обновлено: {ts})")
    except Exception as e:
        print(f"⚠️  IMDb недоступен: {e} — продолжаем без IMDb рейтингов")


@app.on_event("shutdown")
async def shutdown():
    if http_client:
        await http_client.aclose()


# ─── Картинки TMDB через сервер ──────────────────────────────────────────────
# У части провайдеров image.tmdb.org не открывается (DNS отвечает 127.0.0.1),
# и в приложении вместо постеров пустые карточки. Сервер стоит за границей
# и до TMDB достаёт, поэтому картинки идут через него. Ответ кэшируется на
# устройстве надолго: путь картинки у TMDB не меняется никогда.
_IMG_SIZES = {"w92", "w154", "w185", "w300", "w342", "w500", "w780", "w1280", "original"}
_IMG_NAME = re.compile(r"^[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png|svg|webp)$")
_IMG_TYPES = {"jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png",
              "svg": "image/svg+xml", "webp": "image/webp"}


@app.get("/img/{size}/{name}")
async def tmdb_image(size: str, name: str):
    from fastapi.responses import Response
    if size not in _IMG_SIZES or not _IMG_NAME.match(name):
        raise HTTPException(404, "Нет такой картинки")
    try:
        r = await http_client.get(f"https://image.tmdb.org/t/p/{size}/{name}")
    except httpx.HTTPError:
        raise HTTPException(502, "TMDB не ответил")
    if r.status_code != 200:
        raise HTTPException(404 if r.status_code == 404 else 502, "Картинка недоступна")
    ext = name.rsplit(".", 1)[1].lower()
    return Response(
        r.content,
        media_type=r.headers.get("content-type", _IMG_TYPES[ext]),
        headers={"Cache-Control": "public, max-age=31536000, immutable"},
    )


@app.get("/ping")
def ping():
    """Самый лёгкий ответ, без базы: будильник для Render (см. .github/workflows/keepalive.yml)."""
    return {"ok": True}


@app.get("/health")
def health_check():
    """Пинг для поддержания Render + Neon живыми. Делает SELECT 1 к БД.
    При мёртвом соединении автоматически сбрасывает пул и переподключается."""
    try:
        conn = database._get_conn()  # внутри уже валидирует и переподключает при надобности
        cur = conn.cursor()
        cur.execute("SELECT 1")
        conn.close()
        return {"ok": True, "db": "alive"}
    except Exception as e:
        # Последняя попытка — полный сброс пула
        try:
            database._reset_pool()
            conn = database._get_conn()
            conn.cursor().execute("SELECT 1")
            conn.close()
            return {"ok": True, "db": "reconnected"}
        except Exception as e2:
            return {"ok": False, "error": str(e2)}


async def tmdb_get(path: str, **params) -> dict:
    r = await http_client.get(
        f"{TMDB_BASE}{path}",
        params={"api_key": TMDB_API_KEY, "language": "ru-RU", **params},
    )
    r.raise_for_status()
    return r.json()


# ─── Google Books helpers ─────────────────────────────────────────────────────

async def books_get(path: str, **params) -> dict:
    p = {**params}
    if GOOGLE_BOOKS_API_KEY:
        p["key"] = GOOGLE_BOOKS_API_KEY
    r = await http_client.get(f"{GOOGLE_BOOKS_BASE}{path}", params=p)
    r.raise_for_status()
    return r.json()


def normalize_book(item: dict) -> dict:
    vi = item.get("volumeInfo", {})
    # cover: prefer https, zoom=2 for larger thumbnail
    cover = ""
    img = vi.get("imageLinks", {})
    raw = img.get("thumbnail") or img.get("smallThumbnail") or ""
    if raw:
        cover = raw.replace("http://", "https://")
        if "zoom=" not in cover:
            cover += "&zoom=2" if "?" in cover else "?zoom=2"
        else:
            cover = cover.replace("zoom=1", "zoom=2")
    return {
        "id":             item.get("id", ""),
        "title":          vi.get("title", "Без названия"),
        "author":         ", ".join(vi.get("authors") or []),
        "cover":          cover,
        "description":    vi.get("description", ""),
        "rating":         vi.get("averageRating"),
        "ratings_count":  vi.get("ratingsCount"),
        "page_count":     vi.get("pageCount"),
        "published_date": vi.get("publishedDate", ""),
        "genres":         vi.get("categories") or [],
        "language":       vi.get("language", ""),
        "publisher":      vi.get("publisher", ""),
    }


_books_cache: dict = {}
_BOOKS_TTL = 3600


# ─── Утилиты ──────────────────────────────────────────────────────────────────

async def enrich_with_imdb(items: list, media_type: str = "movie", fetch_unknown: bool = False) -> list:
    """Добавляет imdb_rating / imdb_vote_count к каждому фильму из кэша.
    Если fetch_unknown=True — дополнительно запрашивает external_ids у TMDB
    для новых фильмов (используется только для коротких списков ~20 штук).
    """
    if not items or not imdb_loader.has_imdb_data():
        return items

    tmdb_ids = [m["id"] for m in items]

    # 1. Известные маппинги из кэша
    known_map = database.get_imdb_mappings_batch(tmdb_ids, media_type)

    # 2. Загружаем external_ids для незнакомых (только для коротких списков)
    if fetch_unknown:
        unknown_ids = [mid for mid in tmdb_ids if mid not in known_map]
        if unknown_ids:
            prefix = "/tv" if media_type == "tv" else "/movie"

            async def _fetch_ext(mid: int):
                try:
                    data = await tmdb_get(f"{prefix}/{mid}/external_ids")
                    iid  = data.get("imdb_id")
                    if iid:
                        database.save_imdb_mapping(mid, iid, media_type)
                        return (mid, iid)
                except Exception:
                    pass
                return (mid, None)

            results = await asyncio.gather(*[_fetch_ext(mid) for mid in unknown_ids])
            for tmdb_id, imdb_id in results:
                if imdb_id:
                    known_map[tmdb_id] = imdb_id

    # 3. Батч-поиск рейтингов IMDb
    imdb_ids   = list(set(known_map.values()))
    imdb_stats = imdb_loader.get_imdb_stats_batch(imdb_ids)

    # 4. Добавляем поля к каждому фильму
    enriched = []
    for item in items:
        imdb_id = known_map.get(item["id"])
        if imdb_id and imdb_id in imdb_stats:
            stats = imdb_stats[imdb_id]
            item  = {**item,
                     "imdb_rating":     round(stats["rating"], 1),
                     "imdb_vote_count": stats["vote_count"]}
        enriched.append(item)
    return enriched


def normalize_tv(item: dict) -> dict:
    """Приводит поля сериала к единому формату с фильмом."""
    item.setdefault("title", item.get("name", ""))
    item.setdefault("release_date", item.get("first_air_date", ""))
    return item


# ─── Авторизация ──────────────────────────────────────────────────────────────

class RegisterRequest(BaseModel):
    budget_sync: bool = False
    username:     str
    display_name: str
    password:     str

class LoginRequest(BaseModel):
    budget_sync: bool = False
    username: str
    password: str = ""

@app.post("/auth/register")
def register(req: RegisterRequest):
    username     = req.username.strip().lower()
    display_name = req.display_name.strip()
    password     = req.password.strip()
    if not username or not display_name:
        raise HTTPException(400, "Логин и имя не могут быть пустыми")
    if not password or len(password) < 4:
        raise HTTPException(400, "Пароль должен быть не короче 4 символов")
    hashed = pwd_context.hash(password)
    user = database.create_user(username, display_name, hashed)
    if not user:
        raise HTTPException(409, "Такой логин уже занят")
    if req.budget_sync:
        user["budget_session"] = budget_cloud.start_session(user["id"])
    return user

@app.post("/auth/login")
def login(req: LoginRequest):
    user = database.get_user_by_username(req.username.strip().lower())
    if not user:
        raise HTTPException(404, "Пользователь не найден")
    # Обратная совместимость: если пароль ещё не задан — пускаем без проверки
    if user.get("password_hash"):
        if not pwd_context.verify(req.password, user["password_hash"]):
            raise HTTPException(401, "Неверный пароль")
    result = {"id": user["id"], "username": user["username"], "display_name": user["display_name"]}
    if req.budget_sync:
        result["budget_session"] = budget_cloud.start_session(user["id"])
    return result

@app.get("/auth/user/{user_id}")
def get_user(user_id: int):
    user = database.get_user_by_id(user_id)
    if not user:
        raise HTTPException(404, "Пользователь не найден")
    return user


# ─── Жанры / студии ───────────────────────────────────────────────────────────

@app.get("/genres")
async def get_genres(media_type: str = "movie"):
    path = "/genre/tv/list" if media_type == "tv" else "/genre/movie/list"
    data = await tmdb_get(path)
    return data.get("genres", [])


@app.get("/studios")
def get_studios(media_type: str = "movie"):
    return TV_NETWORKS if media_type == "tv" else STUDIOS


# ─── Поиск / популярные ───────────────────────────────────────────────────────

@app.get("/search/person")
async def search_persons(q: str):
    if not q.strip():
        raise HTTPException(400, "Пустой запрос")
    data = await tmdb_get("/search/person", query=q)
    return data.get("results", [])[:8]


@app.get("/search")
async def search_movies(q: str, media_type: str = "movie", user_id: int = 1):
    if not q.strip():
        raise HTTPException(400, "Пустой запрос")
    path = "/search/tv" if media_type == "tv" else "/search/movie"
    data = await tmdb_get(path, query=q)
    items = data.get("results", [])[:10]
    if media_type == "tv":
        items = [normalize_tv(m) for m in items]
    watched_map   = database.get_watched_map(media_type, user_id)
    watchlist_ids = database.get_watchlist_ids(media_type, user_id)
    # media_type — явно: у TMDB его нет в ответах /search/tv, и сериал
    # из поиска открывался в приложении как фильм.
    return [{**m,
             "media_type":   media_type,
             "is_watched":   m["id"] in watched_map,
             "user_rating":  watched_map.get(m["id"], {}).get("user_rating"),
             "is_watchlist": m["id"] in watchlist_ids} for m in items]


# In-memory кэш популярного без user-specific полей.
# Раз в 10 мин обновляется фоном; обычно делает 1 TMDB + до 20 параллельных
# /external_ids для IMDb mapping — это самая дорогая часть homepage.
import time as _time
_popular_cache = {}   # {media_type: (timestamp, list[item_without_user_fields])}
_POPULAR_TTL = 600    # 10 минут


@app.get("/popular")
async def popular_movies(media_type: str = "movie", user_id: int = 1):
    now = _time.time()
    cached = _popular_cache.get(media_type)
    if cached and now - cached[0] < _POPULAR_TTL:
        items = cached[1]
    else:
        path = "/tv/popular" if media_type == "tv" else "/movie/popular"
        data = await tmdb_get(path)
        items = data.get("results", [])
        if media_type == "tv":
            items = [normalize_tv(m) for m in items]
        items = await enrich_with_imdb(items, media_type, fetch_unknown=True)
        _popular_cache[media_type] = (now, items)

    # User-specific аннотации добавляем на каждый запрос (это дёшево с пулом+индексами)
    watched_map   = database.get_watched_map(media_type, user_id)
    watchlist_ids = database.get_watchlist_ids(media_type, user_id)
    return [{**m,
             "is_watched":   m["id"] in watched_map,
             "user_rating":  watched_map.get(m["id"], {}).get("user_rating"),
             "is_watchlist": m["id"] in watchlist_ids} for m in items]


# ─── Детали фильма / сериала ──────────────────────────────────────────────────
# Кэш TMDB-части (не зависит от пользователя). user-specific (is_watched, оценка)
# добавляется на каждый запрос отдельно — это быстро (один DB-look-up).
# Ограничен по размеру: без предела он копил каждую открытую карточку
# навсегда, а на бесплатном Render всего 512 МБ памяти.
from collections import OrderedDict
_details_cache: "OrderedDict" = OrderedDict()   # {(movie_id, media_type): (timestamp, tmdb_only_dict)}
_DETAILS_TTL = 600     # 10 минут
_DETAILS_MAX = 300     # карточек в памяти; самые давние вытесняются


async def _fetch_details_tmdb(movie_id: int, media_type: str) -> dict:
    """Возвращает кэшированный или свежезагруженный TMDB-блок деталей фильма."""
    cache_key = (movie_id, media_type)
    now = _time.time()
    cached = _details_cache.get(cache_key)
    if cached and now - cached[0] < _DETAILS_TTL:
        _details_cache.move_to_end(cache_key)
        return cached[1]

    prefix = "/tv" if media_type == "tv" else "/movie"
    details, credits, ext_ids = await asyncio.gather(
        tmdb_get(f"{prefix}/{movie_id}"),
        tmdb_get(f"{prefix}/{movie_id}/credits"),
        tmdb_get(f"{prefix}/{movie_id}/external_ids"),
    )
    if media_type == "tv":
        normalize_tv(details)

    cast = [{"id": p["id"], "name": p["name"], "character": p.get("character", ""), "profile_path": p.get("profile_path")} for p in credits.get("cast", [])[:12]]
    director = director_id = None
    if media_type == "tv":
        creators = details.get("created_by", [])
        if creators:
            director = creators[0].get("name")
            director_id = creators[0].get("id")
    else:
        for p in credits.get("crew", []):
            if p.get("job") == "Director":
                director = p["name"]; director_id = p["id"]; break

    studios  = [{"id": c["id"], "name": c["name"], "logo": c.get("logo_path")} for c in details.get("production_companies", [])]
    countries = [c["iso_3166_1"] for c in details.get("production_countries", [])]

    out = {**details, "cast": cast, "director": director, "director_id": director_id,
           "studios": studios, "countries": countries}

    if media_type == "tv":
        out["seasons_count"]  = details.get("number_of_seasons")
        out["episodes_count"] = details.get("number_of_episodes")

    imdb_id = ext_ids.get("imdb_id")
    if imdb_id:
        database.save_imdb_mapping(movie_id, imdb_id, media_type)
        if imdb_loader.has_imdb_data():
            imdb_stats = imdb_loader.get_imdb_stats_by_id(imdb_id)
            if imdb_stats:
                out["imdb_vote_count"] = int(imdb_stats["vote_count"])
                out["imdb_rating"]     = round(float(imdb_stats["rating"]), 1)

    _details_cache[cache_key] = (now, out)
    _details_cache.move_to_end(cache_key)
    while len(_details_cache) > _DETAILS_MAX:
        _details_cache.popitem(last=False)
    return out


@app.get("/movie/{movie_id}/details")
async def movie_details(movie_id: int, media_type: str = "movie", user_id: int = 1):
    out = dict(await _fetch_details_tmdb(movie_id, media_type))  # копия чтобы не мутировать кэш

    # User-specific аннотации добавляем на каждый запрос (дёшево с пулом+индексами)
    entry        = database.get_watched_entry(movie_id, media_type, user_id)
    watched_info = {"user_rating": entry["user_rating"], "review": entry["review"]} if entry else None
    out["is_watched"]   = entry is not None
    out["is_watchlist"] = database.is_watchlist(movie_id, media_type, user_id)
    out["watched_info"] = watched_info

    return out


# ─── Актёр / режиссёр ─────────────────────────────────────────────────────────

@app.get("/person/{person_id}/movies")
async def person_movies(person_id: int, media_type: str = "movie"):
    credits_path = f"/person/{person_id}/tv_credits" if media_type == "tv" else f"/person/{person_id}/movie_credits"
    person, credits = await asyncio.gather(
        tmdb_get(f"/person/{person_id}"),
        tmdb_get(credits_path),
    )
    as_cast = credits.get("cast", [])
    as_crew = [m for m in credits.get("crew", []) if m.get("job") in ("Director", "Creator", "Executive Producer")]
    seen = set(); movies = []
    for m in sorted(as_cast + as_crew, key=lambda x: x.get("popularity", 0), reverse=True):
        if m["id"] not in seen and m.get("poster_path"):
            seen.add(m["id"])
            if media_type == "tv":
                normalize_tv(m)
            movies.append(m)
        if len(movies) >= 24: break
    return {"id": person["id"], "name": person["name"], "profile_path": person.get("profile_path"),
            "biography": person.get("biography", ""), "birthday": person.get("birthday"),
            "known_for_department": person.get("known_for_department", ""), "movies": movies}


# ─── Студия ───────────────────────────────────────────────────────────────────

@app.get("/studio/{studio_id}/movies")
async def studio_movies(studio_id: int, media_type: str = "movie", user_id: int = 1):
    path = "/discover/tv" if media_type == "tv" else "/discover/movie"
    data = await tmdb_get(path, with_companies=studio_id, sort_by="popularity.desc")
    items = data.get("results", [])[:20]
    if media_type == "tv":
        items = [normalize_tv(m) for m in items]
    watched_map   = database.get_watched_map(media_type, user_id)
    watchlist_ids = database.get_watchlist_ids(media_type, user_id)
    return [{**m,
             "is_watched":   m["id"] in watched_map,
             "is_watchlist": m["id"] in watchlist_ids} for m in items]


# ─── Похожие / трейлер ────────────────────────────────────────────────────────

@app.get("/similar/{movie_id}")
async def similar_movies(movie_id: int, media_type: str = "movie", user_id: int = 1):
    prefix = "/tv" if media_type == "tv" else "/movie"
    data = await tmdb_get(f"{prefix}/{movie_id}/recommendations")
    items = data.get("results", [])[:10]
    if media_type == "tv":
        items = [normalize_tv(m) for m in items]
    watched_map   = database.get_watched_map(media_type, user_id)
    watchlist_ids = database.get_watchlist_ids(media_type, user_id)
    return [{**m,
             "is_watched":   m["id"] in watched_map,
             "is_watchlist": m["id"] in watchlist_ids} for m in items]


@app.get("/trailer/{movie_id}")
async def get_trailer(movie_id: int, media_type: str = "movie"):
    prefix = "/tv" if media_type == "tv" else "/movie"
    data = await tmdb_get(f"{prefix}/{movie_id}/videos")
    def find(vids):
        for v in vids:
            if v.get("site") == "YouTube" and v.get("type") == "Trailer" and "official" in v.get("name","").lower(): return v.get("key")
        for v in vids:
            if v.get("site") == "YouTube" and v.get("type") == "Trailer": return v.get("key")
        for v in vids:
            if v.get("site") == "YouTube": return v.get("key")
        return None
    key = find(data.get("results", []))
    if not key:
        data_en = await tmdb_get(f"{prefix}/{movie_id}/videos", language="en-US")
        key = find(data_en.get("results", []))
    if not key: raise HTTPException(404, "Трейлер не найден")
    return {"key": key}


# ─── Серии сезона ─────────────────────────────────────────────────────────────

@app.get("/tv/{show_id}/season/{season_number}")
async def tv_season_episodes(show_id: int, season_number: int):
    data = await tmdb_get(f"/tv/{show_id}/season/{season_number}")
    return [
        {
            "episode_number": ep.get("episode_number"),
            "name":           ep.get("name", ""),
            "air_date":       ep.get("air_date", ""),
            "overview":       ep.get("overview", ""),
            "vote_average":   ep.get("vote_average"),
            "runtime":        ep.get("runtime"),
            "still_path":     ep.get("still_path"),
        }
        for ep in data.get("episodes", [])
    ]


# ─── Сериалы: продолжить просмотр, отметки серий, новые серии ────────────────

class TvProgressRequest(BaseModel):
    title:         str = ""
    poster_path:   Optional[str] = None
    backdrop_path: Optional[str] = None
    season:        int = 1
    episode:       int = 1
    source:        Optional[str] = None
    user_id:       int = 1


class EpisodesWatchedRequest(BaseModel):
    season:   int
    episodes: list[int]
    watched:  bool = True
    user_id:  int = 1


@app.get("/tv/progress")
def tv_progress(user_id: int = 1, limit: int = 10):
    """Последние открытые сериалы: на какой серии и в каком источнике остановились."""
    return database.get_tv_progress(user_id, max(1, min(limit, 30)))


@app.put("/tv/progress/{show_id}")
def save_tv_progress(show_id: int, req: TvProgressRequest):
    if req.season < 0 or req.episode < 1:
        raise HTTPException(400, "Неверный номер серии")
    return database.save_tv_progress(
        req.user_id, show_id, req.title, req.poster_path, req.backdrop_path,
        req.season, req.episode, req.source,
    )


@app.delete("/tv/progress/{show_id}")
def delete_tv_progress(show_id: int, user_id: int = 1):
    """Убрать сериал из «Продолжить просмотр»."""
    database.delete_tv_progress(user_id, show_id)
    return {"ok": True}


class TvFollowRequest(BaseModel):
    title:       str = ""
    poster_path: Optional[str] = None
    user_id:     int = 1


@app.get("/tv/follows")
def tv_follows(user_id: int = 1):
    """Избранные сериалы — о их новых сериях напоминает «Сегодня»."""
    return database.get_tv_follows(user_id)


@app.put("/tv/follows/{show_id}")
def follow_tv(show_id: int, req: TvFollowRequest):
    database.follow_tv(req.user_id, show_id, req.title, req.poster_path)
    return {"ok": True}


@app.delete("/tv/follows/{show_id}")
def unfollow_tv(show_id: int, user_id: int = 1):
    database.unfollow_tv(user_id, show_id)
    return {"ok": True}


@app.get("/tv/{show_id}/watched-episodes")
def watched_episodes(show_id: int, user_id: int = 1):
    return database.get_watched_episodes(user_id, show_id)


@app.post("/tv/{show_id}/watched-episodes")
def mark_episodes(show_id: int, req: EpisodesWatchedRequest):
    """Отметить или снять одну серию или сразу весь сезон."""
    if len(req.episodes) > 500:
        raise HTTPException(400, "Слишком много серий за раз")
    database.set_episodes_watched(req.user_id, show_id, req.season, req.episodes, req.watched)
    return {"ok": True}


# Даты выхода серий меняются редко, а сериалов в списке бывает десятки —
# держим только нужные поля, по часу, и не больше 500 сериалов.
_tv_air_cache: "OrderedDict" = OrderedDict()   # {show_id: (timestamp, dict)}
_TV_AIR_TTL = 3600
_TV_AIR_MAX = 500


async def _tv_air_info(show_id: int) -> dict | None:
    now = _time.time()
    cached = _tv_air_cache.get(show_id)
    if cached and now - cached[0] < _TV_AIR_TTL:
        return cached[1]
    try:
        d = await tmdb_get(f"/tv/{show_id}")
    except Exception:
        return cached[1] if cached else None
    info = {
        "title":         d.get("name") or d.get("original_name") or "",
        "poster_path":   d.get("poster_path"),
        "backdrop_path": d.get("backdrop_path"),
        "next":          d.get("next_episode_to_air"),
        "last":          d.get("last_episode_to_air"),
    }
    _tv_air_cache[show_id] = (now, info)
    _tv_air_cache.move_to_end(show_id)
    while len(_tv_air_cache) > _TV_AIR_MAX:
        _tv_air_cache.popitem(last=False)
    return info


@app.get("/tv/upcoming")
async def tv_upcoming(user_id: int = 1, days_ahead: int = 30, days_back: int = 7):
    """Новые серии сериалов, которые человек ждёт или смотрит.

    Сериалы — избранные, из «Продолжить просмотр» и из «Хочу посмотреть».
    Для каждого: ближайшая серия, если она выйдет в ближайшие days_ahead дней,
    и последняя вышедшая, если она свежая (days_back) и ещё не отмечена
    просмотренной. За избранными следим внимательнее: горизонт вдвое дальше,
    и в списке они идут первыми — ради них человек и нажал «В избранное».
    """
    from datetime import date, timedelta

    watchlist = await asyncio.to_thread(database.get_watchlist, "tv", user_id)
    progress = await asyncio.to_thread(database.get_tv_progress, user_id, 30)
    follows = await asyncio.to_thread(database.get_tv_follows, user_id)
    # Избранные — первыми, чтобы предел в 40 сериалов их никогда не отрезал.
    show_ids = list(dict.fromkeys(
        [f["show_id"] for f in follows] + [p["show_id"] for p in progress] + [m["movie_id"] for m in watchlist]
    ))[:40]
    if not show_ids:
        return []

    infos = await asyncio.gather(*(_tv_air_info(sid) for sid in show_ids))
    seen = await asyncio.to_thread(database.get_watched_episode_keys, user_id, show_ids)

    today = date.today()
    ahead = max(0, min(days_ahead, 90))
    back = max(0, min(days_back, 30))
    in_progress = {p["show_id"] for p in progress}
    favorites = {f["show_id"] for f in follows}

    def parse(raw):
        try:
            return date.fromisoformat(raw) if raw else None
        except ValueError:
            return None

    out = []
    for sid, info in zip(show_ids, infos):
        if not info:
            continue
        fav = sid in favorites
        horizon = today + timedelta(days=min(ahead * 2, 90) if fav else ahead)
        oldest = today - timedelta(days=min(back * 2, 30) if fav else back)
        candidates = []
        nxt, last = info.get("next"), info.get("last")
        if nxt:
            candidates.append(nxt)
        if last and not (nxt and nxt.get("id") == last.get("id")):
            candidates.append(last)
        for ep in candidates:
            air = parse(ep.get("air_date"))
            if air is None or air < oldest or air > horizon:
                continue
            season, number = ep.get("season_number"), ep.get("episode_number")
            if air <= today and (sid, season, number) in seen:
                continue
            out.append({
                "show_id":       sid,
                "title":         info["title"],
                "poster_path":   info["poster_path"],
                "backdrop_path": info["backdrop_path"],
                "season":        season,
                "episode":       number,
                "name":          ep.get("name") or "",
                "air_date":      air.isoformat(),
                "watching":      sid in in_progress,
                "favorite":      fav,
            })
    out.sort(key=lambda e: (not e["favorite"], e["air_date"], e["title"]))
    return out


# ─── Любимые актёры ──────────────────────────────────────────────────────────

@app.get("/watched/top-actors")
async def watched_top_actors(limit: int = 30, user_id: int = 1):
    from collections import Counter
    all_watched = database.get_watched("movie", user_id) + database.get_watched("tv", user_id)
    actor_entries:     dict[str, list] = {}
    actor_movie_count: dict[str, int]  = {}
    actor_tv_count:    dict[str, int]  = {}
    for m in all_watched:
        mt = m.get("media_type", "movie")
        for name in (m.get("cast_names") or []):
            if name not in actor_entries:
                actor_entries[name]     = []
                actor_movie_count[name] = 0
                actor_tv_count[name]    = 0
            actor_entries[name].append({
                "movie_id":    m["movie_id"],
                "title":       m.get("title", ""),
                "user_rating": m.get("user_rating"),
                "poster_path": m.get("poster_path", ""),
                "media_type":  mt,
            })
            if mt == "tv":
                actor_tv_count[name]    += 1
            else:
                actor_movie_count[name] += 1

    sorted_actors = sorted(actor_entries.items(), key=lambda x: len(x[1]), reverse=True)[:limit]
    if not sorted_actors:
        return []
    fav_ids = {a["actor_id"] for a in database.get_favorite_actors(user_id)}
    search_results = await asyncio.gather(
        *[tmdb_get("/search/person", query=name) for name, _ in sorted_actors],
        return_exceptions=True,
    )
    actors = []
    for (name, movies_list), result in zip(sorted_actors, search_results):
        person_id = profile_path = None
        if not isinstance(result, Exception) and result.get("results"):
            p = result["results"][0]
            person_id    = p["id"]
            profile_path = p.get("profile_path")
        actors.append({
            "name":         name,
            "id":           person_id,
            "profile_path": profile_path,
            "movie_count":  actor_movie_count.get(name, 0),
            "tv_count":     actor_tv_count.get(name, 0),
            "is_favorite":  person_id in fav_ids if person_id else False,
            "movies":       sorted(movies_list, key=lambda x: x.get("user_rating") or 0, reverse=True),
        })
    return actors


@app.get("/person/{person_id}/watched-appearances")
async def person_watched_appearances(person_id: int, user_id: int = 1):
    movie_credits, tv_credits = await asyncio.gather(
        tmdb_get(f"/person/{person_id}/movie_credits"),
        tmdb_get(f"/person/{person_id}/tv_credits"),
    )
    watched_movie = {m["movie_id"]: m for m in database.get_watched("movie", user_id)}
    watched_tv    = {m["movie_id"]: m for m in database.get_watched("tv", user_id)}
    seen: set[int] = set()
    results = []
    for item in movie_credits.get("cast", []) + movie_credits.get("crew", []):
        if item["id"] in watched_movie and item["id"] not in seen:
            seen.add(item["id"])
            w = watched_movie[item["id"]]
            results.append({**item, "media_type": "movie", "user_rating": w.get("user_rating")})
    for item in tv_credits.get("cast", []) + tv_credits.get("crew", []):
        if item["id"] in watched_tv and item["id"] not in seen:
            seen.add(item["id"])
            w = watched_tv[item["id"]]
            normalize_tv(item)
            results.append({**item, "media_type": "tv", "user_rating": w.get("user_rating")})
    return sorted(results, key=lambda x: x.get("user_rating") or 0, reverse=True)


class FavoriteActorRequest(BaseModel):
    actor_id:     int
    actor_name:   str
    profile_path: Optional[str] = None
    user_id:      int = 1


@app.get("/favorite-actors")
def get_favorite_actors(user_id: int = 1):
    return database.get_favorite_actors(user_id)


@app.post("/favorite-actors")
def add_favorite_actor(req: FavoriteActorRequest):
    database.add_favorite_actor(req.actor_id, req.actor_name, req.profile_path, req.user_id)
    return {"message": "Добавлен в избранные"}


@app.delete("/favorite-actors/{actor_id}")
def remove_favorite_actor(actor_id: int, user_id: int = 1):
    database.remove_favorite_actor(actor_id, user_id)
    return {"message": "Убран из избранных"}


# ─── Просмотренное ────────────────────────────────────────────────────────────

@app.get("/watched")
async def get_watched(media_type: str = "movie", user_id: int = 1):
    items = database.get_watched(media_type, user_id)
    for m in items:
        m["id"] = m.get("movie_id")
    # fetch_unknown=False: используем только закэшированные маппинги, не идём в TMDB
    items = await enrich_with_imdb(items, media_type, fetch_unknown=False)
    return items


class WatchedRequest(BaseModel):
    movie_id:   int
    media_type: str = "movie"
    user_id:    int = 1

class RateRequest(BaseModel):
    movie_id:     int
    rating:       int
    media_type:   str = "movie"
    review:       Optional[str] = None
    user_id:      int = 1
    platform:     Optional[str] = None
    watched_date: Optional[str] = None


@app.post("/watched")
async def add_watched(req: WatchedRequest):
    prefix = "/tv" if req.media_type == "tv" else "/movie"
    try:
        details, credits = await asyncio.gather(
            tmdb_get(f"{prefix}/{req.movie_id}"),
            tmdb_get(f"{prefix}/{req.movie_id}/credits"),
        )
    except httpx.HTTPError:
        raise HTTPException(404, "Не найдено")
    if req.media_type == "tv":
        normalize_tv(details)
    genres     = [g["name"] for g in details.get("genres", [])]
    director   = next((p["name"] for p in credits.get("crew", []) if p.get("job") == "Director"), None)
    if req.media_type == "tv" and not director:
        creators = details.get("created_by", [])
        director = creators[0].get("name") if creators else None
    cast_names = [p["name"] for p in credits.get("cast", [])[:5]]
    added = database.add_watched({
        "id": details["id"], "title": details["title"], "genres": genres,
        "overview": details.get("overview", ""), "poster_path": details.get("poster_path", ""),
        "vote_average": details.get("vote_average", 0.0),
        "director": director, "cast_names": cast_names,
    }, req.media_type, req.user_id)
    if not added: raise HTTPException(409, "Уже в просмотренном")
    return {"message": f"«{details['title']}» добавлено в просмотренное"}


@app.post("/watched/rate")
async def rate_watched(req: RateRequest):
    if not 1 <= req.rating <= 10:
        raise HTTPException(400, "Оценка от 1 до 10")
    if not database.is_watched(req.movie_id, req.media_type, req.user_id):
        prefix = "/tv" if req.media_type == "tv" else "/movie"
        try:
            details, credits = await asyncio.gather(
                tmdb_get(f"{prefix}/{req.movie_id}"),
                tmdb_get(f"{prefix}/{req.movie_id}/credits"),
            )
            if req.media_type == "tv":
                normalize_tv(details)
            genres     = [g["name"] for g in details.get("genres", [])]
            director   = next((p["name"] for p in credits.get("crew", []) if p.get("job") == "Director"), None)
            cast_names = [p["name"] for p in credits.get("cast", [])[:5]]
            database.add_watched({
                "id": details["id"], "title": details["title"], "genres": genres,
                "overview": details.get("overview", ""), "poster_path": details.get("poster_path", ""),
                "vote_average": details.get("vote_average", 0.0),
                "director": director, "cast_names": cast_names,
            }, req.media_type, req.user_id)
        except Exception:
            raise HTTPException(404, "Не найдено")
    if not database.rate_watched(req.movie_id, req.rating, req.review, req.media_type, req.user_id,
                                  platform=req.platform, watched_date=req.watched_date):
        raise HTTPException(404, "Не найдено в просмотренном")
    return {"message": "Оценка сохранена"}


@app.delete("/watched/{movie_id}")
def remove_watched(movie_id: int, media_type: str = "movie", user_id: int = 1):
    if not database.remove_watched(movie_id, media_type, user_id): raise HTTPException(404, "Не найден")
    return {"message": "Удалено"}


# ─── К просмотру ──────────────────────────────────────────────────────────────

@app.get("/watchlist")
async def get_watchlist(media_type: str = "movie", user_id: int = 1):
    items = database.get_watchlist(media_type, user_id)
    for m in items:
        m["id"] = m.get("movie_id")
    # fetch_unknown=False: используем только закэшированные маппинги, не идём в TMDB
    items = await enrich_with_imdb(items, media_type, fetch_unknown=False)
    return items


class MovieRequest(BaseModel):
    movie_id:   int
    media_type: str = "movie"
    user_id:    int = 1


@app.post("/watchlist")
async def add_watchlist(req: MovieRequest):
    prefix = "/tv" if req.media_type == "tv" else "/movie"
    try:
        item = await tmdb_get(f"{prefix}/{req.movie_id}")
    except httpx.HTTPError:
        raise HTTPException(404, "Не найден")
    if req.media_type == "tv":
        normalize_tv(item)
    genres = [g["name"] for g in item.get("genres", [])]
    release_date = item.get("release_date") or item.get("first_air_date", "")
    release_year = int(release_date[:4]) if release_date and len(release_date) >= 4 else None
    prod_countries = item.get("production_countries", [])
    country = prod_countries[0]["iso_3166_1"] if prod_countries else None
    added = database.add_watchlist({
        "id": item["id"], "title": item["title"], "genres": genres,
        "overview": item.get("overview", ""), "poster_path": item.get("poster_path", ""),
        "vote_average": item.get("vote_average", 0.0),
        "release_year": release_year,
        "country": country,
    }, req.media_type, req.user_id)
    if not added: raise HTTPException(409, "Уже в списке")
    return {"message": f"«{item['title']}» добавлен"}


class WatchlistCategoryUpdate(BaseModel):
    category:   str
    media_type: str = "movie"
    user_id:    int = 1


@app.patch("/watchlist/{movie_id}/category")
def update_watchlist_category(movie_id: int, req: WatchlistCategoryUpdate):
    if req.category not in {"must_see", "not_sure", "last_resort"}:
        raise HTTPException(400, "Недопустимая категория")
    updated = database.update_watchlist_category(movie_id, req.category, req.media_type, req.user_id)
    if not updated:
        raise HTTPException(404, "Не найден")
    return {"message": "Категория обновлена"}


@app.delete("/watchlist/{movie_id}")
def remove_watchlist(movie_id: int, media_type: str = "movie", user_id: int = 1):
    if not database.remove_watchlist(movie_id, media_type, user_id): raise HTTPException(404, "Не найден")
    return {"message": "Удалено"}


# ─── Отклонённые ──────────────────────────────────────────────────────────────

@app.get("/dismissed")
def get_dismissed(media_type: str = "movie", user_id: int = 1):
    items = database.get_dismissed(media_type, user_id)
    # Как в /watched и /watchlist: id — это TMDB, а не номер строки в базе.
    # Иначе карточка из «Отклонённых» открывала чужой фильм, а плеер не находил его.
    for m in items:
        if m.get("movie_id"):
            m["id"] = m["movie_id"]
    return items


class DismissRequest(BaseModel):
    movie_id:   int
    media_type: str = "movie"
    user_id:    int = 1


@app.post("/dismiss")
async def dismiss_movie(req: DismissRequest):
    prefix = "/tv" if req.media_type == "tv" else "/movie"
    try:
        details, credits = await asyncio.gather(
            tmdb_get(f"{prefix}/{req.movie_id}"),
            tmdb_get(f"{prefix}/{req.movie_id}/credits"),
        )
        if req.media_type == "tv":
            normalize_tv(details)
        cast_names   = [p["name"] for p in credits.get("cast", [])[:3]]
        country      = details.get("production_countries", [{}])[0].get("iso_3166_1") if details.get("production_countries") else None
        studio_names = [c["name"] for c in details.get("production_companies", [])[:3]]
        database.dismiss_movie({
            "id":           details["id"],
            "title":        details.get("title", ""),
            "genres":       [g["name"] for g in details.get("genres", [])],
            "cast_names":   cast_names,
            "country":      country,
            "studio_names": studio_names,
        }, req.media_type, req.user_id)
    except Exception:
        database.dismiss_movie({"id": req.movie_id, "title": "", "genres": [], "cast_names": [], "country": None, "studio_names": []}, req.media_type, req.user_id)
    return {"message": "Скрыто"}


@app.delete("/dismissed/{movie_id}")
def undismiss_movie(movie_id: int, media_type: str = "movie", user_id: int = 1):
    database.remove_dismissed(movie_id, media_type, user_id)
    return {"message": "Возвращено"}


# ─── Книги ────────────────────────────────────────────────────────────────────

class BookReadRequest(BaseModel):
    book_id: str
    user_id: int = 1

class BookRateRequest(BaseModel):
    book_id: str
    rating:  int
    review:  Optional[str] = None
    user_id: int = 1

class BookWishlistRequest(BaseModel):
    book_id: str
    user_id: int = 1


@app.get("/books/popular")
async def books_popular(user_id: int = 1):
    now = _time.time()
    cached = _books_cache.get("popular")
    if cached and now - cached[0] < _BOOKS_TTL:
        items = cached[1]
    else:
        queries = [
            "bestseller fiction novel",
            "award winning thriller",
            "classic literature must read",
        ]
        results = await asyncio.gather(
            *[books_get("/volumes", q=q, maxResults=20, orderBy="relevance") for q in queries],
            return_exceptions=True,
        )
        seen: set = set()
        items = []
        for res in results:
            if isinstance(res, Exception):
                continue
            for item in res.get("items", []):
                bid = item.get("id")
                if not bid or bid in seen:
                    continue
                b = normalize_book(item)
                vi = item.get("volumeInfo", {})
                if b["cover"] and (b["description"] or vi.get("description")):
                    seen.add(bid)
                    items.append(b)
        # Пустую подборку не запоминаем: обычно это Google ответил 429
        # (квота без ключа общая на всех), и через минуту всё наладится.
        # Иначе экран «Книги» оставался пустым целый час.
        if items:
            _books_cache["popular"] = (now, items)

    read_ids    = {r["book_id"] for r in database.get_books_read(user_id)}
    wish_ids    = {w["book_id"] for w in database.get_books_wishlist(user_id)}
    return [{**b, "is_read": b["id"] in read_ids, "is_wishlist": b["id"] in wish_ids} for b in items]


@app.get("/books/search")
async def books_search(q: str = "", user_id: int = 1):
    if not q.strip():
        raise HTTPException(400, "Пустой запрос")
    try:
        data = await books_get("/volumes", q=q, maxResults=20, printType="books", orderBy="relevance")
    except httpx.HTTPStatusError as e:
        # 429 — Google исчерпал квоту: без GOOGLE_BOOKS_API_KEY она общая на
        # всех и кончается постоянно. Говорим это прямо, а не «500».
        if e.response.status_code == 429:
            raise HTTPException(503, "Google Books временно не отвечает: исчерпана квота. Попробуй позже")
        raise HTTPException(502, "Google Books не ответил")
    except httpx.HTTPError:
        raise HTTPException(502, "Google Books не ответил")
    items = [normalize_book(i) for i in data.get("items", [])]
    read_ids = {r["book_id"] for r in database.get_books_read(user_id)}
    wish_ids = {w["book_id"] for w in database.get_books_wishlist(user_id)}
    return [{**b, "is_read": b["id"] in read_ids, "is_wishlist": b["id"] in wish_ids} for b in items]


@app.get("/books/read")
def get_books_read(user_id: int = 1):
    return database.get_books_read(user_id)


@app.post("/books/read")
async def add_book_read(req: BookReadRequest):
    try:
        data = await books_get(f"/volumes/{req.book_id}")
        book = normalize_book(data)
    except Exception:
        raise HTTPException(404, "Книга не найдена в Google Books")
    added = database.add_book_read(book, req.user_id)
    if not added:
        raise HTTPException(409, "Уже в прочитанных")
    return {"message": f"«{book['title']}» добавлена в прочитанные"}


@app.post("/books/read/rate")
async def rate_book(req: BookRateRequest):
    if not 1 <= req.rating <= 10:
        raise HTTPException(400, "Оценка от 1 до 10")
    # auto-add if not read yet
    if not database.is_book_read(req.book_id, req.user_id):
        try:
            data = await books_get(f"/volumes/{req.book_id}")
            book = normalize_book(data)
            database.add_book_read(book, req.user_id)
        except Exception:
            raise HTTPException(404, "Книга не найдена")
    if not database.rate_book(req.book_id, req.rating, req.review, req.user_id):
        raise HTTPException(404, "Не найдено в прочитанных")
    return {"message": "Оценка сохранена"}


@app.delete("/books/read/{book_id}")
def remove_book_read(book_id: str, user_id: int = 1):
    if not database.remove_book_read(book_id, user_id):
        raise HTTPException(404, "Не найдено")
    return {"message": "Удалено"}


@app.get("/books/wishlist")
def get_books_wishlist(user_id: int = 1):
    return database.get_books_wishlist(user_id)


@app.post("/books/wishlist")
async def add_book_wishlist(req: BookWishlistRequest):
    try:
        data = await books_get(f"/volumes/{req.book_id}")
        book = normalize_book(data)
    except Exception:
        raise HTTPException(404, "Книга не найдена в Google Books")
    added = database.add_book_wishlist(book, req.user_id)
    if not added:
        raise HTTPException(409, "Уже в списке")
    return {"message": f"«{book['title']}» добавлена в список"}


@app.delete("/books/wishlist/{book_id}")
def remove_book_wishlist(book_id: str, user_id: int = 1):
    if not database.remove_book_wishlist(book_id, user_id):
        raise HTTPException(404, "Не найдено")
    return {"message": "Удалено"}


@app.get("/books/suggest")
async def books_suggest(query: str = "", user_id: int = 1):
    if not ai_configured():
        raise HTTPException(status_code=503, detail="AI недоступен")

    import json, re

    read_books = database.get_books_read(user_id)
    read_titles = [b["title"] for b in read_books if b.get("title")][:30]
    already_read = ", ".join(read_titles) if read_titles else "none"

    example = '[{"title": "The Name of the Wind", "author": "Patrick Rothfuss", "year": 2007, "reason": "Одна фраза"}]'

    if query.strip():
        prompt = f"""You are a strict book recommendation engine. Follow the user's request EXACTLY.

USER REQUEST: "{query}"

ALREADY READ (NEVER recommend): {already_read}

Recommend exactly 12 books strictly matching the USER REQUEST.
OUTPUT: ONLY a raw JSON array. Original English titles. reason in Russian, one short sentence.
Example: {example}"""
    else:
        author_counts = {}
        genre_counts = {}
        for b in read_books:
            if b.get("author"): author_counts[b["author"]] = author_counts.get(b["author"], 0) + 1
            for g in (b.get("genres") or []): genre_counts[g] = genre_counts.get(g, 0) + 1
        top_authors = [a for a,_ in sorted(author_counts.items(), key=lambda x: -x[1])[:5]]
        top_genres  = [g for g,_ in sorted(genre_counts.items(),  key=lambda x: -x[1])[:5]]

        prompt = f"""You are a book expert. Recommend books based on reading history.

Favorite authors: {", ".join(top_authors) if top_authors else "various"}
Favorite genres: {", ".join(top_genres) if top_genres else "various"}
ALREADY READ (DO NOT recommend): {already_read}

Recommend exactly 12 books the user hasn't read yet.
OUTPUT: ONLY a raw JSON array. Original English titles. reason in Russian.
Example: {example}"""

    try:
        raw = await ai_complete(prompt, max_tokens=2500, temperature=0.7 if query else 0.9)
        raw = re.sub(r'^```[a-z]*\s*', '', raw)
        raw = re.sub(r'\s*```$', '', raw).strip()
        match_json = re.search(r'\[.*\]', raw, re.DOTALL)
        if not match_json:
            raise HTTPException(503, "AI не вернул JSON")
        suggestions = json.loads(match_json.group())
    except HTTPException:
        raise
    except AIUnavailable as e:
        raise HTTPException(e.status, str(e))
    except Exception as e:
        msg = str(e)
        if "429" in msg or "too_many_requests" in msg or "queue_exceeded" in msg:
            raise HTTPException(429, "AI сейчас перегружен — подожди минуту и попробуй снова 🙏")
        raise HTTPException(503, f"Ошибка AI: {msg}")

    async def lookup(h, item):
        title = item.get("title", "").strip()
        author = item.get("author", "").strip()
        reason = item.get("reason", "")
        if not title: return None
        try:
            q = f"{title} {author}".strip()
            params = {"key": GOOGLE_BOOKS_API_KEY, "q": q, "maxResults": 3, "printType": "books"}
            r = await h.get(f"{GOOGLE_BOOKS_BASE}/volumes", params=params)
            items_data = r.json().get("items", [])
            if not items_data: return None
            book = normalize_book(items_data[0])
            book["ai_reason"] = reason
            read_ids = {b["book_id"] for b in database.get_books_read(user_id)}
            book["is_read"] = book["id"] in read_ids
            book["is_wishlist"] = database.is_book_wishlist(book["id"], user_id)
            return book
        except Exception:
            return None

    async with httpx.AsyncClient(timeout=30) as h:
        results = await asyncio.gather(*[lookup(h, s) for s in suggestions[:12]])
    books = [r for r in results if r]
    return {"books": books}


@app.get("/books/{book_id}/details")
async def book_details(book_id: str, user_id: int = 1):
    try:
        data = await books_get(f"/volumes/{book_id}")
        book = normalize_book(data)
    except Exception:
        raise HTTPException(404, "Книга не найдена")
    entry = database.get_book_read_entry(book_id, user_id)
    book["is_read"]      = entry is not None
    book["is_wishlist"]  = database.is_book_wishlist(book_id, user_id)
    book["user_rating"]  = entry["user_rating"] if entry else None
    book["review"]       = entry["review"] if entry else None
    return book


@app.get("/books/{book_id}/similar")
async def book_similar(book_id: str):
    try:
        data  = await books_get(f"/volumes/{book_id}")
        vi    = data.get("volumeInfo", {})
        cats  = vi.get("categories") or []
        authors = vi.get("authors") or []
        q = cats[0] if cats else (authors[0] if authors else "")
        if not q:
            return []
        res = await books_get("/volumes", q=q, maxResults=12)
        items = [normalize_book(i) for i in res.get("items", []) if i.get("id") != book_id]
        return [b for b in items if b["cover"]][:8]
    except Exception:
        return []


# ─── Рекомендации ─────────────────────────────────────────────────────────────

@app.get("/recommendations")
async def get_recommendations(country: str = "", studio_id: int = 0, media_type: str = "movie", user_id: int = 1):
    watched = database.get_watched(media_type, user_id)
    if not watched:
        what = "сериал" if media_type == "tv" else "фильм"
        raise HTTPException(400, f"Добавь хотя бы один {what} в просмотренное")

    dismissed     = database.get_dismissed(media_type, user_id)
    dismissed_ids = {m["movie_id"] for m in dismissed}

    is_tv = media_type == "tv"
    discover_path = "/discover/tv" if is_tv else "/discover/movie"

    # ── Строим большой пул кандидатов (~2000 единиц) ──────────────────────────
    genre_map_data = await tmdb_get("/genre/tv/list" if is_tv else "/genre/movie/list")
    genre_map      = {g["id"]: g["name"] for g in genre_map_data["genres"]}

    from collections import Counter
    from datetime import date, timedelta

    tasks = []

    # country может быть "JP" или "JP,KR,RU" — список через запятую
    country_list = [c.strip().upper() for c in country.split(",") if c.strip()] if country else []
    country_mode = bool(country_list or studio_id)

    MIN_VOTES_TMDB  = 20
    MIN_VOTES_GENRE = 20
    MIN_VOTES_ACTOR = 20

    if studio_id:
        studio_base = {"with_networks": studio_id} if is_tv else {"with_companies": studio_id}
    else:
        studio_base = {}

    # ── Вычисляем топ жанры ────────────────────────────────────────────────
    genre_counts = Counter()
    for m in watched:
        weight = m.get("user_rating") or 5
        if weight >= 7:
            for g in m.get("genres", []):
                name = g if isinstance(g, str) else g.get("name", "")
                if name: genre_counts[name] += weight
    top_genres = [name for name, _ in genre_counts.most_common(5)]
    genre_name_to_id = {v: k for k, v in genre_map.items()}

    # ── Вычисляем топ актёры ───────────────────────────────────────────────
    actor_scores = Counter()
    for m in watched:
        weight = m.get("user_rating") or 0
        if weight >= 8:
            for a in (m.get("cast_names") or [])[:3]:
                actor_scores[a] += weight
    top_actors = [name for name, _ in actor_scores.most_common(5)]

    actor_search_tasks = [tmdb_get("/search/person", query=name) for name in top_actors]
    actor_results_raw = await asyncio.gather(*actor_search_tasks, return_exceptions=True)
    actor_ids = []
    for result in actor_results_raw:
        if isinstance(result, Exception): continue
        persons = result.get("results", [])
        if persons:
            actor_ids.append(persons[0]["id"])

    # ── Строим задачи для одного base-фильтра ─────────────────────────────
    recent_date_key = "first_air_date.gte" if is_tv else "primary_release_date.gte"
    recent_sort     = "first_air_date.desc" if is_tv else "primary_release_date.desc"
    rec_prefix      = "/tv" if is_tv else "/movie"
    on_air_path     = "/tv/on_the_air" if is_tv else "/movie/now_playing"

    def build_tasks(base, pp, pt, pr, pg, pa, global_mode=False):
        t = []
        if global_mode:
            top_w = sorted(
                [m for m in watched if (m.get("user_rating") or 0) >= 7],
                key=lambda m: m.get("user_rating") or 0, reverse=True
            )[:10]
            t += [tmdb_get(f"{rec_prefix}/{m['movie_id']}/recommendations", page=p)
                  for m in top_w for p in range(1, 4)]
            t += [tmdb_get(on_air_path, page=p) for p in range(1, pr + 1)]
        else:
            six_months_ago = (date.today() - timedelta(days=180)).strftime("%Y-%m-%d")
            t += [tmdb_get(discover_path, page=p,
                           sort_by=recent_sort,
                           **{recent_date_key: six_months_ago},
                           **base)
                  for p in range(1, pr + 1)]

        t += [tmdb_get(discover_path, page=p,
                       sort_by="popularity.desc",
                       **{"vote_count.gte": MIN_VOTES_TMDB}, **base)
              for p in range(1, pp + 1)]
        t += [tmdb_get(discover_path, page=p,
                       sort_by="vote_average.desc",
                       **{"vote_count.gte": MIN_VOTES_TMDB}, **base)
              for p in range(1, pt + 1)]

        for gname in top_genres:
            gid = genre_name_to_id.get(gname)
            if gid:
                t += [tmdb_get(discover_path, page=p,
                               with_genres=gid, sort_by="popularity.desc",
                               **{"vote_count.gte": MIN_VOTES_GENRE}, **base)
                      for p in range(1, pg + 1)]
        for pid in actor_ids:
            t += [tmdb_get(discover_path, page=p,
                           with_cast=pid, sort_by="popularity.desc",
                           **{"vote_count.gte": MIN_VOTES_ACTOR}, **base)
                  for p in range(1, pa + 1)]
        return t

    if not country_list:
        # ── Глобальный режим: полный пул ──────────────────────────────────
        tasks += build_tasks(studio_base, pp=30, pt=15, pr=5, pg=5, pa=4, global_mode=True)
    else:
        # ── Режим стран: для каждой страны — пропорционально уменьшенный пул
        n  = len(country_list)
        pp = max(5, 30 // n)
        pt = max(3, 15 // n)
        pr = max(2, 5  // n)
        pg = max(2, 5  // n)
        pa = max(2, 4  // n)
        print(f"🌍 Страны: {country_list}, страниц на страну: popular={pp} top={pt} recent={pr}")
        for sel_country in country_list:
            country_base = {"with_origin_country": sel_country, **studio_base}
            tasks += build_tasks(country_base, pp=pp, pt=pt, pr=pr, pg=pg, pa=pa)

    # ── Выполняем все запросы параллельно ─────────────────────────────────────
    results = await asyncio.gather(*tasks, return_exceptions=True)

    candidates = []
    for r in results:
        if isinstance(r, Exception): continue
        candidates.extend(r.get("results", []))

    # Убираем дубли
    seen   = set()
    unique = []
    for m in candidates:
        if m["id"] not in seen:
            seen.add(m["id"])
            unique.append(m)

    # Язык → страна (fallback когда TMDB не возвращает origin_country)
    _LANG_COUNTRY = {
        "en": "US", "ja": "JP", "ko": "KR", "zh": "CN", "fr": "FR",
        "de": "DE", "it": "IT", "es": "ES", "ru": "RU", "pt": "BR",
        "hi": "IN", "sv": "SE", "tr": "TR", "da": "DK", "no": "NO",
        "fi": "FI", "pl": "PL", "nl": "NL", "th": "TH", "ar": "EG",
    }

    # Добавляем жанры, нормализуем TV-поля и заполняем origin_country
    for movie in unique:
        movie["genres"] = [{"name": genre_map[gid]} for gid in movie.get("genre_ids", []) if gid in genre_map]
        if is_tv:
            normalize_tv(movie)
        if not movie.get("origin_country"):
            lang = movie.get("original_language", "")
            if lang in _LANG_COUNTRY:
                movie["origin_country"] = [_LANG_COUNTRY[lang]]

    label = "сериалов" if is_tv else "фильмов"
    print(f"📦 До фильтра: {len(unique)} {label}")

    # ── Фильтр по TMDB vote_count — убираем ноунеймов ────────────────────────
    # IMDb рейтинг показывается в деталях фильма через /external_ids,
    # но для фильтрации 2000 кандидатов используем TMDB vote_count как прокси.
    min_tmdb = 50 if country_mode else 100
    unique = [m for m in unique if m.get("vote_count", 0) >= min_tmdb]
    print(f"📦 После фильтра: {len(unique)} {label} (TMDB vote_count >= {min_tmdb})")

    print(f"📦 Итого кандидатов: {len(unique)} фильмов")

    recs = recommender.get_recommendations(
        watched      = watched,
        candidates   = unique,
        dismissed    = dismissed,
        top_n        = 2000,
        dismissed_ids = dismissed_ids,
    )

    recs = await enrich_with_imdb(recs, media_type, fetch_unknown=False)
    return recs


# ─── Профиль / статистика ─────────────────────────────────────────────────────

@app.get("/profile/stats")
def get_profile_stats(user_id: int = 1):
    from collections import Counter

    movies = database.get_watched("movie", user_id)
    tv     = database.get_watched("tv",    user_id)
    all_watched = movies + tv

    if not all_watched:
        return {"total": 0, "movies": 0, "tv": 0}

    def genre_name(g):
        if isinstance(g, str):  return g
        if isinstance(g, dict): return g.get("name", "")
        return ""

    # Рейтинги — раздельно по типу
    movie_rated = [m for m in movies if m.get("user_rating") is not None]
    tv_rated    = [m for m in tv     if m.get("user_rating") is not None]
    all_rated   = movie_rated + tv_rated
    avg_rating  = round(sum(m["user_rating"] for m in all_rated) / len(all_rated), 1) if all_rated else None

    rating_dist = {
        str(i): {
            "movie": sum(1 for m in movie_rated if m["user_rating"] == i),
            "tv":    sum(1 for m in tv_rated    if m["user_rating"] == i),
        } for i in range(1, 11)
    }

    # Жанры — раздельно по типу
    movie_genre_cnt = Counter(genre_name(g) for m in movies for g in (m.get("genres") or []) if genre_name(g))
    tv_genre_cnt    = Counter(genre_name(g) for m in tv     for g in (m.get("genres") or []) if genre_name(g))
    all_genre_names = set(list(movie_genre_cnt.keys()) + list(tv_genre_cnt.keys()))
    top_genres = sorted(
        [{"name": n,
          "movie_count": movie_genre_cnt.get(n, 0),
          "tv_count":    tv_genre_cnt.get(n, 0),
          "total":       movie_genre_cnt.get(n, 0) + tv_genre_cnt.get(n, 0)}
         for n in all_genre_names],
        key=lambda x: x["total"], reverse=True
    )[:8]

    # Режиссёры
    all_directors = [m["director"] for m in all_watched if m.get("director")]

    # Топ по оценке пользователя
    top_rated = sorted(
        [m for m in all_watched if m.get("user_rating") is not None],
        key=lambda x: x["user_rating"], reverse=True
    )[:6]

    # Monthly stats grouped by watched_date or added_at
    from datetime import datetime as dt
    monthly = {}
    for m in all_watched:
        raw = m.get("watched_date") or m.get("added_at")
        if raw:
            try:
                key = str(raw)[:7]  # "YYYY-MM"
                dt.strptime(key, "%Y-%m")
                if key not in monthly:
                    monthly[key] = {"movie": 0, "tv": 0}
                if m.get("media_type") == "tv":
                    monthly[key]["tv"] += 1
                else:
                    monthly[key]["movie"] += 1
            except Exception:
                pass

    # Platform stats
    platform_cnt = Counter(m.get("platform") for m in all_watched if m.get("platform"))

    return {
        "total":               len(all_watched),
        "movies":              len(movies),
        "tv":                  len(tv),
        "rated_count":         len(all_rated),
        "avg_rating":          avg_rating,
        "rating_distribution": rating_dist,
        "top_genres":          top_genres,
        "top_directors":       [{"name": n, "count": c} for n, c in Counter(all_directors).most_common(6)],
        "top_rated":           [{"title": m["title"], "rating": m["user_rating"], "poster": m.get("poster_path")} for m in top_rated],
        "monthly_stats":       monthly,
        "platform_stats":      dict(platform_cnt.most_common()),
    }


@app.get("/profile/analyze")
async def analyze_profile(user_id: int = 1):
    if not ai_configured():
        raise HTTPException(status_code=503, detail="AI анализ временно недоступен")

    from collections import Counter

    movies = database.get_watched("movie", user_id)
    tv     = database.get_watched("tv",    user_id)
    all_watched = movies + tv

    if len(all_watched) < 3:
        raise HTTPException(status_code=400, detail="Отметь хотя бы 3 фильма, чтобы получить анализ")

    # Собираем данные для промпта
    all_rated = [m for m in all_watched if m.get("user_rating") is not None]
    avg_rating = round(sum(m["user_rating"] for m in all_rated) / len(all_rated), 1) if all_rated else None

    def genre_name(g):
        if isinstance(g, str):  return g
        if isinstance(g, dict): return g.get("name", "")
        return ""

    genre_cnt = Counter(genre_name(g) for m in all_watched for g in (m.get("genres") or []) if genre_name(g))
    top_genres = [f"{name} ({cnt})" for name, cnt in genre_cnt.most_common(6)]

    director_cnt = Counter(m["director"] for m in all_watched if m.get("director"))
    top_directors = [f"{name} ({cnt})" for name, cnt in director_cnt.most_common(4)]

    top_rated_titles = [
        f"{m['title']} — {m['user_rating']}/10"
        for m in sorted(all_rated, key=lambda x: x["user_rating"], reverse=True)[:8]
    ]
    low_rated_titles = [
        f"{m['title']} — {m['user_rating']}/10"
        for m in sorted(all_rated, key=lambda x: x["user_rating"])[:4]
        if m["user_rating"] <= 5
    ]

    prompt = f"""Ты мой друг-киноман, который знает всё о кино. Посмотри что я смотрел и расскажи мне о моём вкусе — как другу, неформально, на "ты". Без воды и канцелярщины.

Вот что я смотрел:
- Фильмов: {len(movies)}, сериалов: {len(tv)}
- Оценил {len(all_rated)} из {len(all_watched)}, средняя оценка: {avg_rating or "пока нет"}
- Жанры которые чаще всего смотрю: {", ".join(top_genres) if top_genres else "разные"}
- Режиссёры: {", ".join(top_directors) if top_directors else "разные"}
- Что поставил высокие оценки: {", ".join(top_rated_titles) if top_rated_titles else "пока нет"}
- Что не понравилось: {", ".join(low_rated_titles) if low_rated_titles else "ничего"}

Напиши 3 коротких абзаца на русском:
1. Какой у меня вкус — что я люблю, в чём моя фишка
2. Что интересного ты заметил в моих оценках — может какая-то закономерность
3. Что конкретно посоветуешь посмотреть — 2-3 названия с коротким объяснением почему

Пиши как живой человек, с характером. Можно с лёгкой иронией если уместно."""

    try:
        analysis = await ai_complete(prompt, max_tokens=600, temperature=0.8)
        return {"analysis": analysis}
    except AIUnavailable as e:
        raise HTTPException(e.status, str(e))
    except Exception as e:
        raise HTTPException(status_code=503, detail=f"Ошибка AI: {str(e)}")


# ─── Что посмотреть вечером ───────────────────────────────────────────────────

@app.get("/ai/tonight")
async def ai_tonight(
    user_id: int = 1,
    mood: str = "",
    max_minutes: int = 0,
    company: str = "",
    kind: str = "any",
):
    """Подборка на вечер: настроение, свободное время и с кем смотришь.

    Запрос собирается в фразу для /ai/suggest, а длительность проверяется
    по TMDB уже после ответа модели: модели часто ошибаются в хронометраже.
    """
    parts = ["Подбери, что посмотреть сегодня вечером."]
    if mood.strip():
        parts.append(f"Настроение: {mood.strip()}.")
    if company.strip():
        parts.append(f"Смотрю: {company.strip()}.")
    if kind == "movie":
        parts.append("Только полнометражные фильмы, без сериалов.")
    elif kind == "tv":
        parts.append("Только сериалы.")
    if max_minutes > 0:
        if kind == "tv":
            parts.append(f"Серия должна быть не длиннее {max_minutes} минут.")
        else:
            parts.append(
                f"Есть не больше {max_minutes} минут: фильмы не длиннее {max_minutes} минут, "
                "сериалы — только с короткими сериями."
            )

    # Вкус как ориентир: с текстовым запросом /ai/suggest его не учитывает.
    rated = [
        m for m in database.get_watched("movie", user_id) + database.get_watched("tv", user_id)
        if m.get("user_rating")
    ]
    favorites = [m["title"] for m in sorted(rated, key=lambda m: m["user_rating"], reverse=True)[:6]]
    if favorites:
        parts.append("Мне нравились: " + ", ".join(favorites) + ".")

    query = " ".join(parts)
    data = await ai_suggest(user_id=user_id, query=query)
    items = list(data.get("movies") or [])

    async def with_runtime(m: dict) -> dict:
        try:
            details = await tmdb_get(f"/{m.get('media_type', 'movie')}/{m['id']}")
            if m.get("media_type") == "tv":
                runtimes = details.get("episode_run_time") or []
                runtime = runtimes[0] if runtimes else (details.get("last_episode_to_air") or {}).get("runtime")
            else:
                runtime = details.get("runtime")
        except Exception:
            runtime = None
        return {**m, "runtime": runtime or None}

    items = await asyncio.gather(*[with_runtime(m) for m in items])

    if max_minutes > 0:
        # Запас в 10 минут: титры и округления не повод отказываться от фильма.
        fits = [m for m in items if not m.get("runtime") or m["runtime"] <= max_minutes + 10]
        if fits:
            items = fits
    if kind in ("movie", "tv"):
        same_kind = [m for m in items if m.get("media_type") == kind]
        if same_kind:
            items = same_kind

    return {"movies": items[:9], "query": query}


# ─── Итоги года ───────────────────────────────────────────────────────────────

@app.get("/wrapped")
async def get_wrapped(year: int = 0, user_id: int = 1):
    """Кино, книги, деньги и поездки за год — для экрана «Итоги года»."""
    from datetime import date as _date
    year = year or _date.today().year

    watched = database.get_watched("movie", user_id) + database.get_watched("tv", user_id)
    books = database.get_books_read(user_id)
    expenses = []
    for month in range(1, 13):
        expenses += database.get_budget_expenses(user_id, year, month)
    trips = database.get_trips(user_id)

    result = wrapped.build_wrapped(year, watched, books, expenses, trips)

    # Лица любимых актёров — три запроса к TMDB, остальное без сети.
    actors = result["cinema"]["top_actors"][:3]
    found = await asyncio.gather(
        *[tmdb_get("/search/person", query=a["name"]) for a in actors],
        return_exceptions=True,
    )
    for actor, res in zip(actors, found):
        if not isinstance(res, Exception) and res.get("results"):
            actor["profile_path"] = res["results"][0].get("profile_path")

    return result


@app.get("/ai/suggest")
async def ai_suggest(user_id: int = 1, query: str = ""):
    if not ai_configured():
        raise HTTPException(status_code=503, detail="AI не настроен: добавь GROQ_API_KEY или GEMINI_API_KEY на сервере")

    from collections import Counter
    import json, re

    movies  = database.get_watched("movie", user_id)
    tv      = database.get_watched("tv",    user_id)
    all_watched = movies + tv

    # Если пользователь написал запрос — пускаем независимо от истории
    # (AI может рекомендовать по описанию). Без запроса — нужны хотя бы 3
    # просмотренных, иначе анализировать вкус не из чего.
    if not query.strip() and len(all_watched) < 3:
        raise HTTPException(status_code=400, detail="Отметь хотя бы 3 фильма или опиши что хочешь посмотреть в поле ниже")

    watched_ids = {m.get("movie_id") or m.get("id") for m in all_watched}

    def genre_name(g):
        if isinstance(g, str):  return g
        if isinstance(g, dict): return g.get("name", "")
        return ""

    all_rated   = [m for m in all_watched if m.get("user_rating") is not None]
    avg_rating  = round(sum(m["user_rating"] for m in all_rated) / len(all_rated), 1) if all_rated else None
    genre_cnt   = Counter(genre_name(g) for m in all_watched for g in (m.get("genres") or []) if genre_name(g))
    top_genres  = [name for name, _ in genre_cnt.most_common(5)]
    top_titles  = [m["title"] for m in sorted(all_rated, key=lambda x: x["user_rating"], reverse=True)[:8]]
    # Все просмотренные названия — AI должен их исключить
    all_watched_titles = [m["title"] for m in all_watched if m.get("title")]

    example = '[{"title": "The Dark Knight", "year": 2008, "type": "movie", "reason": "Одна фраза"}, {"title": "Breaking Bad", "year": 2008, "type": "tv", "reason": "Одна фраза"}]'

    already_seen = ", ".join(all_watched_titles[:40]) if all_watched_titles else "none"

    if query:
        # ВАЖНО: когда есть текстовый запрос — игнорируем вкус пользователя.
        # Запрос диктует жанр/год/настроение. Историю используем ТОЛЬКО для исключения
        # уже просмотренного. Это убирает галлюцинации типа "ужастик с 2015" → "Veronica Mars 2004".
        prompt = f"""You are a strict movie recommendation engine. Follow the user's request EXACTLY.

USER REQUEST: "{query}"

You MUST obey every constraint in the request:
- If a GENRE is mentioned (horror, comedy, thriller, etc.) — recommend ONLY that genre
- If a YEAR or year range is mentioned (e.g. "since 2015", "from the 90s") — recommend ONLY titles in that range
- If "popular", "highly rated", "blockbuster" is mentioned — recommend only well-known/successful titles
- If a country/language is mentioned — match it
- If a duration/mood is mentioned — match it
- Ignore the user's general taste — match the request literally

ALREADY WATCHED (NEVER recommend any of these): {already_seen}

Recommend exactly 15 titles strictly matching the USER REQUEST.

OUTPUT RULES:
- ONLY a raw JSON array, no markdown, no code blocks, no explanation
- ORIGINAL English titles (as on IMDb/TMDB), NOT translated
- Each item MUST satisfy the user request
- Provide the correct year and type ("movie" or "tv")
- reason in Russian, one short sentence explaining WHY it matches the request

Example output:
{example}"""
    else:
        prompt = f"""You are a movie expert. Recommend movies or TV shows based on user taste.

User taste:
- Favorite genres: {", ".join(top_genres) if top_genres else "various"}
- Highly rated: {", ".join(top_titles) if top_titles else "none yet"}
- Average rating: {avg_rating or "unknown"}

ALREADY WATCHED (DO NOT recommend these): {already_seen}

Recommend exactly 15 movies or TV shows the user has NOT seen yet and would enjoy based on their taste.

IMPORTANT RULES:
- Output ONLY a raw JSON array, no markdown, no code blocks, no explanation
- Use the ORIGINAL English title (as it appears on IMDb/TMDB), not translated
- Only recommend titles that definitely exist on IMDb/TMDB
- Do NOT recommend anything from the "ALREADY WATCHED" list
- reason must be in Russian, one short sentence

Example output:
{example}"""

    try:
        # При запросе — низкая температура для строгого следования ограничениям.
        # Без запроса — выше для разнообразия рекомендаций.
        temp = 0.4 if query else 0.8
        raw = await ai_complete(prompt, max_tokens=2500, temperature=temp)

        # Убираем markdown code blocks
        raw = re.sub(r'^```[a-z]*\s*', '', raw)
        raw = re.sub(r'\s*```$', '', raw)
        raw = raw.strip()

        json_match = re.search(r'\[.*\]', raw, re.DOTALL)
        if not json_match:
            raise HTTPException(status_code=503, detail=f"AI не вернул JSON. Ответ: {raw[:300]}")
        suggestions = json.loads(json_match.group())
    except HTTPException:
        raise
    except AIUnavailable as e:
        raise HTTPException(e.status, str(e))
    except Exception as e:
        msg = str(e)
        if "429" in msg or "too_many_requests" in msg or "queue_exceeded" in msg:
            raise HTTPException(429, "AI сейчас перегружен — подожди минуту и попробуй снова 🙏")
        raise HTTPException(status_code=503, detail=f"Ошибка AI: {msg}")

    # Нормализация названия для сравнения (убираем артикли, lowercase)
    def norm_title(t: str) -> str:
        t = t.lower().strip()
        for prefix in ("the ", "a ", "an "):
            if t.startswith(prefix):
                t = t[len(prefix):]
        return t

    # Набор нормализованных названий просмотренного — для предварительной фильтрации
    watched_titles_norm = {norm_title(m["title"]) for m in all_watched if m.get("title")}

    # Убираем из предложений AI всё что уже смотрели (по названию, не только по TMDB ID)
    suggestions_filtered = [
        s for s in suggestions
        if norm_title(s.get("title", "")) not in watched_titles_norm
    ]

    # Если AI всё равно дал мало нового — используем всё что есть
    candidates = suggestions_filtered if len(suggestions_filtered) >= 6 else suggestions

    # Ищем все фильмы параллельно через /search/multi (ищет и фильмы и сериалы сразу)
    async def tmdb_lookup(h, item):
        title  = item.get("title", "").strip()
        year   = item.get("year")
        reason = item.get("reason", "")
        if not title:
            return None
        try:
            # /search/multi — обходит проблему угадывания типа (movie vs tv)
            params = {"api_key": TMDB_API_KEY, "query": title, "language": "ru-RU"}
            if year:
                params["year"] = year
            r = await h.get(f"{TMDB_BASE}/search/multi", params=params)
            items = [x for x in r.json().get("results", []) if x.get("media_type") in ("movie", "tv")]

            # Попытка 2: без года
            if not items and year:
                params.pop("year", None)
                r = await h.get(f"{TMDB_BASE}/search/multi", params=params)
                items = [x for x in r.json().get("results", []) if x.get("media_type") in ("movie", "tv")]

            # Попытка 3: без language
            if not items:
                r = await h.get(f"{TMDB_BASE}/search/multi", params={"api_key": TMDB_API_KEY, "query": title})
                items = [x for x in r.json().get("results", []) if x.get("media_type") in ("movie", "tv")]

            if not items:
                return None

            m          = items[0]
            tmdb_id    = m["id"]
            media_type = m.get("media_type", "movie")

            if tmdb_id in watched_ids:
                return None

            name_key = "name" if media_type == "tv" else "title"
            date_key = "first_air_date" if media_type == "tv" else "release_date"

            # Если вернулось не кириллическое название — тянем русский перевод
            ru_title = m.get(name_key) or title
            if not any('Ѐ' <= c <= 'ӿ' for c in ru_title):
                try:
                    det = await h.get(
                        f"{TMDB_BASE}/{media_type}/{tmdb_id}",
                        params={"api_key": TMDB_API_KEY, "language": "ru-RU"}
                    )
                    ru_title = det.json().get(name_key) or ru_title
                except Exception:
                    pass

            return {
                "id":          tmdb_id,
                "title":       ru_title,
                "poster_path": m.get("poster_path"),
                "vote_average": m.get("vote_average"),
                date_key:      m.get(date_key, ""),
                "media_type":  media_type,
                "ai_reason":   reason,
            }
        except Exception as e:
            print(f"[tmdb_lookup] '{title}': {e}")
            return None

    async with httpx.AsyncClient(timeout=60) as h:
        found = await asyncio.gather(*[tmdb_lookup(h, item) for item in candidates[:15]])
    results = [r for r in found if r is not None][:12]

    # debug_ai — то, что предложила модель до сверки с TMDB. Фронтенд
    # показывает эти названия, когда сверка ничего не нашла.
    return {
        "movies":   results,
        "debug_ai": [{"title": s.get("title", ""), "year": s.get("year")} for s in candidates[:15]],
    }


# ─── Тетрадь: Задачи ──────────────────────────────────────────────────────────

class TaskCreate(BaseModel):
    title: str
    date: str
    time_str: Optional[str] = None
    tag: Optional[str] = None
    priority: Optional[str] = "normal"
    recurrence: Optional[str] = None   # null | 'daily' | 'weekly:0,2,4'

class TaskUpdate(BaseModel):
    title: Optional[str] = None
    status: Optional[str] = None
    cancel_reason: Optional[str] = None
    time_str: Optional[str] = None
    tag: Optional[str] = None
    date: Optional[str] = None
    recurrence: Optional[str] = None

@app.get("/tasks")
def get_tasks(date: str, user_id: int = 1):
    return database.get_tasks(user_id, date)

@app.get("/tasks/week")
def get_tasks_week(date_from: str, date_to: str, user_id: int = 1):
    return database.get_tasks_range(user_id, date_from, date_to)

@app.post("/tasks")
def create_task(req: TaskCreate, user_id: int = 1):
    return database.add_task(
        user_id, req.title, req.date,
        req.time_str, req.tag, req.priority, req.recurrence
    )

@app.patch("/tasks/{task_id}")
def patch_task(task_id: int, req: TaskUpdate, user_id: int = 1):
    fields = {k: v for k, v in req.dict().items() if v is not None}
    try:
        return database.update_task(task_id, user_id, **fields)
    except ValueError:
        raise HTTPException(404, "Задача не найдена")

@app.delete("/tasks/{task_id}")
def remove_task(task_id: int, user_id: int = 1):
    database.delete_task(task_id, user_id)
    return {"ok": True}

@app.post("/tasks/{task_id}/complete")
def complete_task(task_id: int, date: str, user_id: int = 1):
    database.add_task_completion(task_id, date)
    return {"ok": True}

@app.delete("/tasks/{task_id}/complete")
def uncomplete_task(task_id: int, date: str, user_id: int = 1):
    database.remove_task_completion(task_id, date)
    return {"ok": True}


# ─── Тетрадь: Списки ──────────────────────────────────────────────────────────

class ListCreate(BaseModel):
    name: str
    emoji: str = "📋"

class ListItemCreate(BaseModel):
    title: str

@app.get("/notebook/lists")
def get_lists(user_id: int = 1):
    return database.get_lists(user_id)

@app.post("/notebook/lists")
def create_list(req: ListCreate, user_id: int = 1):
    return database.add_list(user_id, req.name, req.emoji)

@app.delete("/notebook/lists/{list_id}")
def delete_list(list_id: int, user_id: int = 1):
    database.delete_list(list_id, user_id)
    return {"ok": True}

@app.get("/notebook/lists/{list_id}/items")
def get_list_items(list_id: int, user_id: int = 1):
    return database.get_list_items(list_id, user_id)

@app.post("/notebook/lists/{list_id}/items")
def add_list_item(list_id: int, req: ListItemCreate, user_id: int = 1):
    return database.add_list_item(list_id, user_id, req.title)

@app.patch("/notebook/list-items/{item_id}")
def toggle_item(item_id: int, done: bool, user_id: int = 1):
    return database.toggle_list_item(item_id, user_id, done)

@app.delete("/notebook/list-items/{item_id}")
def delete_list_item(item_id: int, user_id: int = 1):
    database.delete_list_item(item_id, user_id)
    return {"ok": True}


# ─── Тетрадь: Заметки ─────────────────────────────────────────────────────────

class NoteCreate(BaseModel):
    body: str = ""
    title: str = ""
    color: str = "yellow"

class NoteUpdate(BaseModel):
    body: Optional[str] = None
    title: Optional[str] = None
    color: Optional[str] = None

@app.get("/notebook/notes")
def get_notes(user_id: int = 1):
    return database.get_notes(user_id)

@app.post("/notebook/notes")
def create_note(req: NoteCreate, user_id: int = 1):
    return database.add_note(user_id, req.body, req.title, req.color)

@app.patch("/notebook/notes/{note_id}")
def update_note(note_id: int, req: NoteUpdate, user_id: int = 1):
    fields = {k: v for k, v in req.dict().items() if v is not None}
    return database.update_note(note_id, user_id, **fields)

@app.delete("/notebook/notes/{note_id}")
def delete_note(note_id: int, user_id: int = 1):
    database.delete_note(note_id, user_id)
    return {"ok": True}


# ─── Тетрадь: Бюджет ──────────────────────────────────────────────────────────

class BudgetCategoryCreate(BaseModel):
    name: str
    emoji: str = "💰"
    plan_monthly: int = 0
    plan_max: int = 0

class BudgetCategoryUpdate(BaseModel):
    name: Optional[str] = None
    emoji: Optional[str] = None
    plan_monthly: Optional[int] = None
    plan_max: Optional[int] = None

class BudgetExpenseCreate(BaseModel):
    date: str
    amount: int
    category_id: Optional[int] = None
    note: Optional[str] = None
    merchant: Optional[str] = None

@app.get("/budget/categories")
def get_budget_categories(user_id: int = 1):
    return database.get_budget_categories(user_id)

@app.post("/budget/categories")
def create_budget_category(req: BudgetCategoryCreate, user_id: int = 1):
    return database.add_budget_category(user_id, req.name, req.emoji, req.plan_monthly, req.plan_max)

@app.patch("/budget/categories/{cat_id}")
def update_budget_category(cat_id: int, req: BudgetCategoryUpdate, user_id: int = 1):
    return database.update_budget_category(cat_id, user_id, req.name, req.emoji, req.plan_monthly, req.plan_max)

@app.delete("/budget/categories/{cat_id}")
def delete_budget_category(cat_id: int, user_id: int = 1):
    database.delete_budget_category(cat_id, user_id)
    return {"ok": True}

@app.get("/budget/expenses")
def get_budget_expenses(year: int, month: int, user_id: int = 1):
    return database.get_budget_expenses(user_id, year, month)

@app.get("/budget/merchants")
def get_budget_merchants(user_id: int = 1):
    return database.get_merchant_suggestions(user_id)

@app.post("/budget/expenses")
def create_budget_expense(req: BudgetExpenseCreate, user_id: int = 1):
    return database.add_budget_expense(
        user_id, req.date, req.amount, req.category_id, req.note, req.merchant
    )

@app.patch("/budget/expenses/{exp_id}")
def update_budget_expense(exp_id: int, req: dict = Body(...), user_id: int = 1):
    return database.update_budget_expense(
        exp_id, user_id,
        amount=req.get("amount"),
        note=req.get("note"),
        category_id=req.get("category_id"),
        merchant=req.get("merchant"),
        date=req.get("date"),
    )

@app.delete("/budget/expenses/month")
def delete_budget_expenses_month(year: int, month: int, user_id: int = 1):
    deleted = database.delete_budget_expenses_month(user_id, year, month)
    return {"deleted": deleted}

@app.delete("/budget/expenses/all")
def delete_budget_expenses_all(user_id: int = 1):
    deleted = database.delete_budget_expenses_all(user_id)
    return {"deleted": deleted}

@app.delete("/budget/expenses/{exp_id}")
def delete_budget_expense(exp_id: int, user_id: int = 1):
    database.delete_budget_expense(exp_id, user_id)
    return {"ok": True}


@app.post("/budget/parse-statement")
async def parse_statement(file: UploadFile):
    """Принимает PDF-выписку, возвращает список распознанных транзакций."""
    from statement_parser import parse_ozon_pdf
    if not file.filename.lower().endswith(".pdf"):
        raise HTTPException(400, "Нужен PDF-файл")
    data = await file.read()
    try:
        transactions = parse_ozon_pdf(data)
    except Exception as e:
        raise HTTPException(500, f"Ошибка парсинга: {e}")
    return {"transactions": transactions, "count": len(transactions)}


@app.post("/budget/import")
def import_expenses(req: dict, user_id: int = 1):
    """Сохраняет подтверждённые транзакции из выписки в budget_expenses."""
    items = req.get("transactions", [])
    saved = 0
    for t in items:
        try:
            # Ищем категорию по имени или создаём «Из выписки»
            cats = database.get_budget_categories(user_id)
            cat_id = None
            cat_name = t.get("category", "Другое")
            cat_emoji = t.get("emoji", "💰")
            for c in cats:
                if c["name"] == cat_name:
                    cat_id = c["id"]
                    break
            if cat_id is None:
                new_cat = database.add_budget_category(user_id, cat_name, cat_emoji, 0)
                cat_id = new_cat["id"]
            database.add_budget_expense(
                user_id,
                t["date"],
                int(t["amount"]),
                cat_id,
                t.get("description", ""),
                t.get("merchant", ""),
            )
            saved += 1
        except Exception:
            continue
    return {"saved": saved}


# ─── Тетрадь: Поездки ─────────────────────────────────────────────────────────

class TripCreate(BaseModel):
    name: str
    emoji: str = "✈️"
    start_date: Optional[str] = None
    end_date: Optional[str] = None
    planned_total: int = 0
    event_type: str = "trip"
    subtitle: str = ""

class TripExpenseCreate(BaseModel):
    date: str
    amount: int = 0
    planned_amount: Optional[int] = None
    planned_max: Optional[int] = None
    category: str = ""
    subcategory: str = ""
    day: str = ""
    note: str = ""
    emoji: str = ""
    city: str = ""

@app.get("/trips")
def get_trips(user_id: int = 1):
    return database.get_trips(user_id)

@app.get("/budget/events")
def get_budget_events(year: int, month: int, user_id: int = 1):
    """Поездки и события пересекающиеся с указанным месяцем."""
    return database.get_trips_for_month(user_id, year, month)

@app.post("/trips")
def create_trip(req: TripCreate, user_id: int = 1):
    return database.add_trip(
        user_id, req.name, req.emoji, req.start_date, req.end_date,
        req.planned_total, req.event_type, req.subtitle
    )

@app.get("/trips/{trip_id}/day-notes")
def get_day_notes(trip_id: int, user_id: int = 1):
    return database.get_trip_day_notes(trip_id)

@app.post("/trips/{trip_id}/day-notes")
def upsert_day_note(trip_id: int, req: dict = Body(...), user_id: int = 1):
    return database.upsert_trip_day_note(trip_id, req["date"], req.get("note",""), req.get("title",""))

@app.delete("/trips/{trip_id}")
def delete_trip(trip_id: int, user_id: int = 1):
    database.delete_trip(trip_id, user_id)
    return {"ok": True}

@app.post("/trips/group")
def group_trips(body: dict, user_id: int = 1):
    """Объединяет две поездки в группу (или добавляет в существующую)."""
    trip_a = int(body["trip_a"])
    trip_b = int(body["trip_b"])
    name   = body.get("name")
    emoji  = body.get("emoji", "📁")
    return database.group_trips(trip_a, trip_b, user_id, name, emoji)

@app.post("/trips/{trip_id}/ungroup")
def ungroup_trip(trip_id: int, user_id: int = 1):
    """Убирает поездку из группы."""
    database.ungroup_trip(trip_id, user_id)
    return {"ok": True}

@app.patch("/trips/{trip_id}")
def patch_trip(trip_id: int, body: dict, user_id: int = 1):
    """Обновляет название/emoji/subtitle/план/даты группы или поездки.

    Если поездка — город внутри группы, даты и план группы пересчитываются
    по её городам, как при объединении."""
    conn = database._get_conn()
    try:
        cur = conn.cursor()
        fields, vals = [], []
        for f in ("name", "emoji", "subtitle", "planned_total"):
            if f in body:
                fields.append(f"{f}=%s"); vals.append(body[f])
        for f in ("start_date", "end_date"):
            if f in body:
                # Пустая строка — сбросить дату.
                fields.append(f"{f}=%s"); vals.append(body[f] or None)
        if not fields:
            return {"ok": True}
        vals += [trip_id, user_id]
        cur.execute(f"UPDATE trips SET {', '.join(fields)} WHERE id=%s AND user_id=%s RETURNING parent_id", vals)
        row = cur.fetchone()
        parent_id = (row["parent_id"] if isinstance(row, dict) else row[0]) if row else None
        if parent_id and any(f in body for f in ("start_date", "end_date", "planned_total")):
            cur.execute("""
                UPDATE trips SET
                  start_date = (SELECT MIN(c.start_date) FROM trips c WHERE c.parent_id = trips.id AND c.start_date IS NOT NULL),
                  end_date   = (SELECT MAX(c.end_date)   FROM trips c WHERE c.parent_id = trips.id AND c.end_date   IS NOT NULL),
                  planned_total = (SELECT COALESCE(SUM(c.planned_total), 0) FROM trips c WHERE c.parent_id = trips.id)
                WHERE trips.id = %s AND trips.user_id = %s
            """, (parent_id, user_id))
        conn.commit()
    finally:
        conn.close()
    return {"ok": True}

@app.get("/trips/{trip_id}/expenses")
def get_trip_expenses(trip_id: int, user_id: int = 1):
    return database.get_trip_expenses(trip_id, user_id)

@app.post("/trips/{trip_id}/expenses")
def add_trip_expense(trip_id: int, req: TripExpenseCreate, user_id: int = 1):
    return database.add_trip_expense(
        trip_id, user_id, req.date, req.amount,
        req.planned_amount, req.category, req.note, req.emoji, req.city,
        req.planned_max, req.subcategory, req.day
    )

@app.patch("/trip-expenses/{exp_id}/amount")
def set_trip_expense_amount(exp_id: int, amount: int, user_id: int = 1):
    return database.update_trip_expense_amount(exp_id, user_id, amount)

@app.patch("/trip-expenses/{exp_id}")
def patch_trip_expense(exp_id: int, body: dict = Body(...), user_id: int = 1):
    return database.update_trip_expense(exp_id, user_id, body)

@app.delete("/trip-expenses/{exp_id}")
def delete_trip_expense(exp_id: int, user_id: int = 1):
    database.delete_trip_expense(exp_id, user_id)
    return {"ok": True}

# ─── Цели (неделя / месяц / год) ───────────────────────────────────────────────────────
@app.get("/goals")
def get_goals(period: str, period_key: str, user_id: int = 1):
    return database.get_goals(user_id, period, period_key)

@app.post("/goals")
def add_goal(body: dict = Body(...), user_id: int = 1):
    text = (body.get("text") or "").strip()
    if not text:
        raise HTTPException(400, "Пустая цель")
    if body.get("period") not in ("week", "month", "year"):
        raise HTTPException(400, "Период: week, month или year")
    tag = (body.get("tag") or "").strip() or None
    return database.add_goal(user_id, body["period"], body["period_key"], text, tag)

@app.patch("/goals/{goal_id}")
def patch_goal(goal_id: int, body: dict = Body(...), user_id: int = 1):
    return database.update_goal(goal_id, user_id, body)

@app.delete("/goals/{goal_id}")
def delete_goal(goal_id: int, user_id: int = 1):
    database.delete_goal(goal_id, user_id)
    return {"ok": True}

# ════════════════════════════════════════════════════════════════
#  ДУРАК
# ════════════════════════════════════════════════════════════════
import durak_logic

class DurakConnectionManager:
    def __init__(self):
        self.rooms: dict[str, list] = {}

    async def connect(self, ws: WebSocket, code: str):
        await ws.accept()
        self.rooms.setdefault(code, []).append(ws)

    def disconnect(self, ws: WebSocket, code: str):
        try: self.rooms.get(code, []).remove(ws)
        except ValueError: pass

    async def broadcast(self, code: str, data: dict):
        for ws in list(self.rooms.get(code, [])):
            try: await ws.send_json(data)
            except: self.disconnect(ws, code)

    async def send_to(self, ws: WebSocket, data: dict):
        try: await ws.send_json(data)
        except: pass

durak_manager = DurakConnectionManager()


def _durak_full_state(code: str) -> tuple:
    """Returns (game, players) or (None, None)."""
    game = database.get_durak_game(code)
    if not game: return None, None
    players = database.get_durak_players(game['id'])
    return game, players


async def _durak_broadcast_state(code: str, game: dict, players: list):
    """Send personalised state to each connected player."""
    state = game.get('state') or {}
    if isinstance(state, str):
        import json
        state = json.loads(state)
    for p in players:
        uid = p['user_id']
        view = durak_logic.public_state(state, uid, players)
        view['my_hand'] = state.get('hands', {}).get(str(uid), [])
        view['game_status'] = game['status']
        view['code'] = code
        # Find the right WS for this player
        for ws in list(durak_manager.rooms.get(code, [])):
            ws_uid = getattr(ws, '_durak_uid', None)
            if ws_uid == uid:
                await durak_manager.send_to(ws, {'type': 'state', 'state': view})


class DurakCreateReq(BaseModel):
    deck_size:      int  = 36
    max_players:    int  = 2
    variant:        str  = 'podkidnoy'
    neighbors_only: bool = False


@app.post('/durak/games')
def durak_create(req: DurakCreateReq, user_id: int = Query(...)):
    if req.deck_size not in (24, 36, 52):
        raise HTTPException(400, 'deck_size must be 24, 36 or 52')
    if not (2 <= req.max_players <= 6):
        raise HTTPException(400, 'max_players must be 2–6')
    if req.variant not in ('podkidnoy', 'perevodnoj'):
        raise HTTPException(400, 'invalid variant')
    code = _gen_code()
    for _ in range(10):
        if not database.get_durak_game(code): break
        code = _gen_code()
    game = database.create_durak_game(
        code, user_id, req.deck_size, req.max_players, req.variant, req.neighbors_only)
    players = database.get_durak_players(game['id'])
    return {'game': game, 'players': players}


@app.get('/durak/games/{code}')
def durak_get(code: str):
    game, players = _durak_full_state(code)
    if not game: raise HTTPException(404, 'Игра не найдена')
    import json
    state = game.get('state') or {}
    if isinstance(state, str): state = json.loads(state)
    game['state'] = state
    return {'game': game, 'players': players}


@app.post('/durak/games/{code}/join')
async def durak_join(code: str, user_id: int = Query(...)):
    game = database.get_durak_game(code)
    if not game: raise HTTPException(404, 'Игра не найдена')
    if game['status'] != 'waiting':
        raise HTTPException(400, 'Игра уже началась или завершена')
    players = database.get_durak_players(game['id'])
    # Already in?
    if any(p['user_id'] == user_id for p in players):
        return {'game': game, 'players': players}
    if len(players) >= game['max_players']:
        raise HTTPException(400, 'Все места заняты')
    seat = len(players)
    database.join_durak_game(game['id'], user_id, seat)
    players = database.get_durak_players(game['id'])
    # Notify existing players
    await durak_manager.broadcast(code, {
        'type': 'player_joined',
        'players': [{'user_id': p['user_id'], 'display_name': p['display_name'], 'seat': p['seat']} for p in players],
    })
    # Auto-start when lobby is full
    if len(players) == game['max_players']:
        player_ids = [p['user_id'] for p in players]
        state = durak_logic.init_game(player_ids, game['deck_size'], game['variant'], game['neighbors_only'])
        database.save_durak_state(code, state, status='active')
        game = database.get_durak_game(code)
        await _durak_broadcast_state(code, game, players)
    return {'game': game, 'players': players}


@app.post('/durak/games/{code}/start')
async def durak_start(code: str, user_id: int = Query(...)):
    game = database.get_durak_game(code)
    if not game: raise HTTPException(404, 'Игра не найдена')
    if game['created_by'] != user_id:
        raise HTTPException(403, 'Только создатель может начать')
    if game['status'] != 'waiting':
        raise HTTPException(400, 'Уже началась')
    players = database.get_durak_players(game['id'])
    if len(players) < 2:
        raise HTTPException(400, 'Нужно минимум 2 игрока')
    player_ids = [p['user_id'] for p in players]
    state = durak_logic.init_game(player_ids, game['deck_size'], game['variant'], game['neighbors_only'])
    database.save_durak_state(code, state, status='active')
    game = database.get_durak_game(code)
    await _durak_broadcast_state(code, game, players)
    return {'ok': True}


@app.websocket('/durak/ws/{code}')
async def durak_ws(websocket: WebSocket, code: str, user_id: int = Query(default=0)):
    await durak_manager.connect(websocket, code)
    websocket._durak_uid = user_id
    import json as _json

    game, players = _durak_full_state(code)
    if game:
        state = game.get('state') or {}
        if isinstance(state, str): state = _json.loads(state)
        game['state'] = state
        if state:
            view = durak_logic.public_state(state, user_id, players)
            view['my_hand'] = state.get('hands', {}).get(str(user_id), [])
            view['game_status'] = game['status']
            view['code'] = code
            await durak_manager.send_to(websocket, {'type': 'state', 'state': view})
        else:
            await durak_manager.send_to(websocket, {
                'type': 'lobby',
                'game': {k: v for k, v in game.items() if k != 'state'},
                'players': [{'user_id': p['user_id'], 'display_name': p['display_name'], 'seat': p['seat']} for p in players],
            })

    try:
        while True:
            data = await websocket.receive_json()
            msg_type = data.get('type')
            game, players = _durak_full_state(code)
            if not game:
                continue
            state = game.get('state') or {}
            if isinstance(state, str): state = _json.loads(state)

            error = None
            new_state = state

            if msg_type == 'attack':
                new_state, error = durak_logic.do_attack(state, user_id, data.get('cards', []))
            elif msg_type == 'defend':
                new_state, error = durak_logic.do_defend(state, user_id, data['attack_card'], data['defense_card'])
            elif msg_type == 'transfer':
                new_state, error = durak_logic.do_transfer(state, user_id, data['card'])
            elif msg_type == 'take':
                new_state, error = durak_logic.do_take(state, user_id)
            elif msg_type == 'done_attack':
                new_state, error = durak_logic.do_done_attack(state, user_id)
            elif msg_type == 'ping':
                await durak_manager.send_to(websocket, {'type': 'pong'})
                continue

            if error:
                await durak_manager.send_to(websocket, {'type': 'error', 'message': error})
                continue

            status = 'finished' if new_state.get('phase') == 'finished' else 'active'
            database.save_durak_state(code, new_state, status=status)
            game = database.get_durak_game(code)
            game['state'] = new_state
            await _durak_broadcast_state(code, game, players)

            if new_state.get('phase') == 'finished':
                loser_id = new_state.get('loser')
                loser_name = next((p['display_name'] for p in players if p['user_id'] == loser_id), '?')
                await durak_manager.broadcast(code, {
                    'type': 'game_over',
                    'loser_id': loser_id,
                    'loser_name': loser_name,
                })

    except WebSocketDisconnect:
        durak_manager.disconnect(websocket, code)


# ════════════════════════════════════════════════════════════════
#  ШАХМАТЫ
# ════════════════════════════════════════════════════════════════

def _gen_code() -> str:
    return "".join(random.choices(string.ascii_uppercase + string.digits, k=6))


class ChessCreateRequest(BaseModel):
    color_choice: str  # 'white' | 'black' | 'random'


@app.post("/chess/games")
def chess_create(req: ChessCreateRequest, user_id: int = Query(...)):
    code = _gen_code()
    for _ in range(10):
        if not database.get_chess_game(code):
            break
        code = _gen_code()

    color = req.color_choice
    if color == "random":
        color = random.choice(["white", "black"])

    white_id = user_id if color == "white" else None
    black_id = user_id if color == "black" else None
    game = database.create_chess_game(code, white_id, black_id)
    return game


@app.get("/chess/games/{code}")
def chess_get(code: str):
    game = database.get_chess_game(code)
    if not game:
        raise HTTPException(404, "Игра не найдена")
    return game


@app.post("/chess/games/{code}/join")
async def chess_join(code: str, user_id: int = Query(...)):
    game = database.get_chess_game(code)
    if not game:
        raise HTTPException(404, "Игра не найдена")
    if game["status"] not in ("waiting",):
        raise HTTPException(400, "Игра уже началась или завершена")
    # Проверяем, что не подключается тот же игрок
    if game["white_user_id"] == user_id or game["black_user_id"] == user_id:
        raise HTTPException(400, "Вы уже в этой игре")
    # Определяем свободный слот
    if game["white_user_id"] is None:
        updated = database.join_chess_game(code, user_id, "white")
    elif game["black_user_id"] is None:
        updated = database.join_chess_game(code, user_id, "black")
    else:
        raise HTTPException(400, "Оба места заняты")
    if not updated:
        raise HTTPException(400, "Не удалось подключиться")
    full_game = database.get_chess_game(code)
    # Сразу уведомляем Player 1 через WebSocket — не ждём когда Player 2 подключит WS
    await chess_manager.broadcast(code, {"type": "game_ready", "game": full_game})
    return full_game


@app.get("/chess/stats")
def chess_stats(user_id: int = Query(...)):
    return database.get_chess_stats(user_id)


@app.get("/chess/history")
def chess_history(user_id: int = Query(...)):
    return database.get_chess_history(user_id)


@app.websocket("/chess/ws/{code}")
async def chess_ws(websocket: WebSocket, code: str, user_id: int = Query(default=0)):
    await chess_manager.connect(websocket, code)
    try:
        # Отправляем текущее состояние сразу при подключении
        game = database.get_chess_game(code)
        if game:
            await chess_manager.send_to(websocket, {"type": "state", "game": game})
            # Если игра уже активна (например, переподключение после обрыва) — шлём game_ready только этому игроку
            if game["white_user_id"] and game["black_user_id"] and game["status"] == "active":
                await chess_manager.send_to(websocket, {"type": "game_ready", "game": game})

        while True:
            data = await websocket.receive_json()
            msg_type = data.get("type")

            if msg_type == "move":
                game = database.update_chess_game(
                    code,
                    fen=data.get("fen"),
                    moves_pgn=data.get("pgn", ""),
                )
                await chess_manager.broadcast(code, {
                    "type": "move",
                    "from":      data.get("from"),
                    "to":        data.get("to"),
                    "fen":       data.get("fen"),
                    "pgn":       data.get("pgn", ""),
                    "promotion": data.get("promotion"),
                    "san":       data.get("san", ""),
                    "user_id":   user_id,
                })

            elif msg_type == "game_over":
                winner = data.get("winner")  # 'white' | 'black' | 'draw'
                database.update_chess_game(
                    code, fen=data.get("fen"), status="finished",
                    winner=winner, moves_pgn=data.get("pgn", ""),
                )
                await chess_manager.broadcast(code, {
                    "type":   "game_over",
                    "winner": winner,
                    "reason": data.get("reason", ""),
                    "fen":    data.get("fen"),
                })

            elif msg_type == "resign":
                game = database.get_chess_game(code)
                if game:
                    winner = "black" if game.get("white_user_id") == user_id else "white"
                    database.update_chess_game(code, status="finished", winner=winner)
                    await chess_manager.broadcast(code, {
                        "type":    "game_over",
                        "winner":  winner,
                        "reason":  "resign",
                        "user_id": user_id,
                    })

            elif msg_type == "draw_offer":
                await chess_manager.broadcast(code, {"type": "draw_offer", "user_id": user_id})

            elif msg_type == "draw_accept":
                database.update_chess_game(code, status="finished", winner="draw")
                await chess_manager.broadcast(code, {
                    "type": "game_over", "winner": "draw", "reason": "agreement",
                })

            elif msg_type == "draw_decline":
                await chess_manager.broadcast(code, {"type": "draw_decline", "user_id": user_id})

            elif msg_type == "ping":
                await chess_manager.send_to(websocket, {"type": "pong"})

    except WebSocketDisconnect:
        chess_manager.disconnect(websocket, code)
        game = database.get_chess_game(code)
        if game and game.get("status") == "active":
            await chess_manager.broadcast(code, {
                "type":    "opponent_disconnected",
                "user_id": user_id,
            })


# ════════════════════════════════════════════════════════════════
#  БИЛЬЯРД
# ════════════════════════════════════════════════════════════════

@app.post("/billiards/games")
def billiards_create(user_id: int = Query(...)):
    code = _gen_code()
    for _ in range(10):
        if not database.get_billiards_game(code):
            break
        code = _gen_code()
    game = database.create_billiards_game(code, user_id)
    return game


@app.get("/billiards/games/{code}")
def billiards_get(code: str):
    game = database.get_billiards_game(code)
    if not game:
        raise HTTPException(404, "Игра не найдена")
    return game


@app.post("/billiards/games/{code}/join")
async def billiards_join(code: str, user_id: int = Query(...)):
    game = database.get_billiards_game(code)
    if not game:
        raise HTTPException(404, "Игра не найдена")
    if game["status"] not in ("waiting",):
        raise HTTPException(400, "Игра уже началась или завершена")
    if game["player1_id"] == user_id:
        raise HTTPException(400, "Вы уже в этой игре")
    updated = database.join_billiards_game(code, user_id)
    if not updated:
        raise HTTPException(400, "Не удалось подключиться")
    full_game = database.get_billiards_game(code)
    await billiards_manager.broadcast(code, {"type": "game_ready", "game": full_game})
    return full_game


@app.websocket("/billiards/ws/{code}")
async def billiards_ws(websocket: WebSocket, code: str, user_id: int = Query(default=0)):
    await billiards_manager.connect(websocket, code)
    try:
        game = database.get_billiards_game(code)
        if game:
            await billiards_manager.send_to(websocket, {"type": "state_sync", "game": game})
            if game["player1_id"] and game["player2_id"] and game["status"] == "active":
                await billiards_manager.send_to(websocket, {"type": "game_ready", "game": game})

        while True:
            data = await websocket.receive_json()
            msg_type = data.get("type")

            if msg_type == "shot":
                await billiards_manager.broadcast(code, {
                    "type":     "shot",
                    "power":    data.get("power"),
                    "rotation": data.get("rotation"),
                    "user_id":  user_id,
                })

            elif msg_type == "state":
                game = database.update_billiards_game(
                    code, state=data.get("state"),
                    status=data.get("status"), winner=data.get("winner"),
                )
                await billiards_manager.broadcast(code, {
                    "type":   "state_sync",
                    "game":   game,
                    "from_user_id": user_id,
                })

            elif msg_type == "resign":
                game = database.get_billiards_game(code)
                if game:
                    winner = game["player2_id"] if game.get("player1_id") == user_id else game["player1_id"]
                    database.update_billiards_game(code, status="finished", winner=winner)
                    await billiards_manager.broadcast(code, {
                        "type":    "game_over",
                        "winner":  winner,
                        "reason":  "resign",
                        "user_id": user_id,
                    })

            elif msg_type == "ping":
                await billiards_manager.send_to(websocket, {"type": "pong"})

    except WebSocketDisconnect:
        billiards_manager.disconnect(websocket, code)
        game = database.get_billiards_game(code)
        if game and game.get("status") == "active":
            await billiards_manager.broadcast(code, {
                "type":    "opponent_disconnected",
                "user_id": user_id,
            })


# ─── Друзья ───────────────────────────────────────────────────────────────────

class FriendRequestBody(BaseModel):
    username: str


@app.get("/friends")
def list_friends(user_id: int = 1):
    return database.get_friends(user_id)


@app.get("/friends/requests")
def list_friend_requests(user_id: int = 1):
    return {
        "incoming": database.get_incoming_requests(user_id),
        "outgoing": database.get_outgoing_requests(user_id),
    }


@app.post("/friends/request")
def send_friend_request(req: FriendRequestBody, user_id: int = 1):
    username = req.username.strip().lower()
    target = database.find_user_public(username)
    if not target:
        raise HTTPException(404, "Пользователь с таким логином не найден")
    if target["id"] == user_id:
        raise HTTPException(400, "Нельзя добавить себя")

    existing = database.get_friendship(user_id, target["id"])
    if existing and existing["status"] == "accepted":
        raise HTTPException(409, "Вы уже друзья")
    if existing and existing["status"] == "pending":
        if existing["recipient_id"] == user_id:
            # Встречная заявка уже есть — сразу принимаем её
            database.accept_friend_request(existing["id"], user_id)
            return {"message": f"Вы теперь друзья с {target['display_name']}", "status": "accepted"}
        raise HTTPException(409, "Заявка уже отправлена")

    created = database.create_friend_request(user_id, target["id"])
    if not created:
        raise HTTPException(409, "Заявка уже отправлена")
    return {"message": f"Заявка отправлена пользователю {target['display_name']}", "status": "pending"}


@app.post("/friends/accept/{friendship_id}")
def accept_friend_request(friendship_id: int, user_id: int = 1):
    if not database.accept_friend_request(friendship_id, user_id):
        raise HTTPException(404, "Заявка не найдена")
    return {"message": "Заявка принята"}


@app.post("/friends/decline/{friendship_id}")
def decline_friend_request(friendship_id: int, user_id: int = 1):
    if not database.decline_friend_request(friendship_id, user_id):
        raise HTTPException(404, "Заявка не найдена")
    return {"message": "Заявка отклонена"}


@app.delete("/friends/{friend_id}")
def remove_friend(friend_id: int, user_id: int = 1):
    if not database.remove_friend(user_id, friend_id):
        raise HTTPException(404, "Друг не найден")
    return {"message": "Удалено из друзей"}


# ─── Виш-лист ─────────────────────────────────────────────────────────────────

class WishlistItemCreate(BaseModel):
    title:    str
    url:      Optional[str] = None
    image:    Optional[str] = None
    price:    Optional[float] = None
    currency: str = "RUB"
    note:     Optional[str] = None
    priority: int = 2


class WishlistItemUpdate(BaseModel):
    title:    Optional[str] = None
    url:      Optional[str] = None
    image:    Optional[str] = None
    price:    Optional[float] = None
    currency: Optional[str] = None
    note:     Optional[str] = None
    priority: Optional[int] = None


class ContributeBody(BaseModel):
    amount: float


def _meta_tag(html: str, *names: str) -> str | None:
    for name in names:
        m = re.search(
            rf'<meta[^>]+(?:property|name)=["\']{re.escape(name)}["\'][^>]+content=["\']([^"\']*)["\']',
            html, re.I,
        )
        if not m:
            m = re.search(
                rf'<meta[^>]+content=["\']([^"\']*)["\'][^>]+(?:property|name)=["\']{re.escape(name)}["\']',
                html, re.I,
            )
        if m:
            return m.group(1)
    return None


@app.get("/wishlist/preview")
async def wishlist_preview(url: str, user_id: int = 1):
    """Достаёт фото/название/цену со страницы товара по Open Graph мета-тегам."""
    if not url.startswith(("http://", "https://")):
        raise HTTPException(400, "Некорректная ссылка")
    try:
        resp = await http_client.get(
            url, headers={"User-Agent": "Mozilla/5.0 (compatible; WishlistBot/1.0)"},
            follow_redirects=True, timeout=10,
        )
        html = resp.text
    except httpx.HTTPError:
        raise HTTPException(502, "Не удалось загрузить страницу")

    title = _meta_tag(html, "og:title", "twitter:title")
    if not title:
        m = re.search(r"<title[^>]*>([^<]*)</title>", html, re.I)
        title = m.group(1).strip() if m else None

    image = _meta_tag(html, "og:image", "twitter:image")
    price_raw = _meta_tag(html, "og:price:amount", "product:price:amount", "twitter:data1")
    currency = _meta_tag(html, "og:price:currency", "product:price:currency")

    price = None
    if price_raw:
        digits = re.sub(r"[^\d.,]", "", price_raw).replace(",", ".")
        try:
            price = float(digits)
        except ValueError:
            price = None

    return {"title": title, "image": image, "price": price, "currency": currency}


@app.post("/wishlist/items")
def create_wishlist_item(req: WishlistItemCreate, user_id: int = 1):
    title = req.title.strip()
    if not title:
        raise HTTPException(400, "Название не может быть пустым")
    if req.priority not in (1, 2, 3, 4):
        raise HTTPException(400, "Приоритет должен быть от 1 до 4")
    return database.add_wishlist_item(
        user_id, title, req.url, req.image, req.price, req.currency, req.note, req.priority
    )


@app.put("/wishlist/items/{item_id}")
def edit_wishlist_item(item_id: int, req: WishlistItemUpdate, user_id: int = 1):
    item = database.get_wishlist_item(item_id)
    if not item or item["user_id"] != user_id:
        raise HTTPException(404, "Вещь не найдена")
    fields = {k: v for k, v in req.dict().items() if v is not None}
    if "priority" in fields and fields["priority"] not in (1, 2, 3, 4):
        raise HTTPException(400, "Приоритет должен быть от 1 до 4")
    if fields:
        database.update_wishlist_item(item_id, user_id, **fields)
    return database.get_wishlist_item(item_id)


@app.delete("/wishlist/items/{item_id}")
def remove_wishlist_item(item_id: int, user_id: int = 1):
    if not database.delete_wishlist_item(item_id, user_id):
        raise HTTPException(404, "Вещь не найдена")
    return {"message": "Удалено"}


@app.post("/wishlist/items/{item_id}/reserve")
def reserve_wishlist_item(item_id: int, user_id: int = 1):
    item = database.get_wishlist_item(item_id)
    if not item:
        raise HTTPException(404, "Вещь не найдена")
    if item["user_id"] == user_id:
        raise HTTPException(400, "Нельзя зарезервировать свой же подарок")
    if not database.are_friends(item["user_id"], user_id):
        raise HTTPException(403, "Нет доступа к этому виш-листу")
    if not database.reserve_wishlist_item(item_id, user_id):
        raise HTTPException(409, "Уже зарезервировано другим другом")
    return {"message": "Вы зарезервировали подарок — владелец не узнает"}


@app.post("/wishlist/items/{item_id}/unreserve")
def unreserve_wishlist_item(item_id: int, user_id: int = 1):
    if not database.unreserve_wishlist_item(item_id, user_id):
        raise HTTPException(404, "Резерв не найден")
    return {"message": "Резерв снят"}


@app.post("/wishlist/items/{item_id}/contribute")
def contribute_wishlist_item(item_id: int, req: ContributeBody, user_id: int = 1):
    item = database.get_wishlist_item(item_id)
    if not item:
        raise HTTPException(404, "Вещь не найдена")
    if item["user_id"] == user_id:
        raise HTTPException(400, "Нельзя скидываться на свой же подарок")
    if not database.are_friends(item["user_id"], user_id):
        raise HTTPException(403, "Нет доступа к этому виш-листу")
    if req.amount <= 0:
        raise HTTPException(400, "Сумма должна быть больше нуля")
    return database.upsert_contribution(item_id, user_id, req.amount)


@app.delete("/wishlist/items/{item_id}/contribute")
def remove_wishlist_contribution(item_id: int, user_id: int = 1):
    if not database.remove_contribution(item_id, user_id):
        raise HTTPException(404, "Вклад не найден")
    return {"message": "Вклад убран"}


@app.get("/wishlist/{owner_id}")
def get_wishlist(owner_id: int, user_id: int = 1):
    if owner_id != user_id and not database.are_friends(owner_id, user_id):
        raise HTTPException(403, "Нет доступа к этому виш-листу")
    return database.get_wishlist_items(owner_id, user_id)


# ─── Раздача фронтенда ───────────────────────────────────────────────────────
# Должно быть ПОСЛЕ всех API-роутов, чтобы не перехватывать /api/* запросы
import uno_logic, game101_logic

# ════════════════════════════════════════════════════════════════
#  УНО + 101 — общий шаблон карточных игр
# ════════════════════════════════════════════════════════════════

class CardGameConnectionManager:
    def __init__(self):
        self.rooms: dict[str, list] = {}

    async def connect(self, ws: WebSocket, code: str):
        await ws.accept()
        self.rooms.setdefault(code, []).append(ws)

    def disconnect(self, ws: WebSocket, code: str):
        try: self.rooms.get(code, []).remove(ws)
        except ValueError: pass

    async def broadcast(self, code: str, data: dict):
        for ws in list(self.rooms.get(code, [])):
            try: await ws.send_json(data)
            except: self.disconnect(ws, code)

    async def send_to(self, ws: WebSocket, data: dict):
        try: await ws.send_json(data)
        except: pass

uno_manager   = CardGameConnectionManager()
g101_manager  = CardGameConnectionManager()


def _card_game_db(prefix: str):
    """Returns (get_game, get_players, create, join, save) for a prefix."""
    import database as db
    return {
        'uno':     (db.get_uno_game, db.get_uno_players, db.create_uno_game, db.join_uno_game, db.save_uno_state),
        'game101': (db.get_game101,  db.get_game101_players, db.create_game101, db.join_game101, db.save_game101_state),
    }[prefix]


async def _card_broadcast_state(mgr, code, game, players, logic_mod):
    import json as _j
    state = game.get('state') or {}
    if isinstance(state, str): state = _j.loads(state)
    for p in players:
        uid = p['user_id']
        view = logic_mod.public_state(state, uid, players)
        view['my_hand'] = state.get('hands', {}).get(str(uid), [])
        view['game_status'] = game['status']
        view['code'] = code
        for ws in list(mgr.rooms.get(code, [])):
            if getattr(ws, '_uid', None) == uid:
                await mgr.send_to(ws, {'type': 'state', 'state': view})


class CardGameCreateReq(BaseModel):
    max_players: int = 4


# ── UNO ────────────────────────────────────────────────────────────────────────

@app.post('/uno/games')
def uno_create(req: CardGameCreateReq, user_id: int = Query(...)):
    if not (2 <= req.max_players <= 10): raise HTTPException(400, 'max_players 2–10')
    code = _gen_code()
    for _ in range(10):
        if not database.get_uno_game(code): break
        code = _gen_code()
    game = database.create_uno_game(code, user_id, req.max_players)
    players = database.get_uno_players(game['id'])
    return {'game': game, 'players': players}

@app.get('/uno/games/{code}')
def uno_get(code: str, user_id: int = Query(default=0)):
    game = database.get_uno_game(code)
    if not game: raise HTTPException(404, 'Игра не найдена')
    import json as _j
    state = game.get('state') or {}
    if isinstance(state, str): state = _j.loads(state)
    players = database.get_uno_players(game['id'])
    # Не отдаём колоду и чужие руки — только публичное представление
    game['state'] = uno_logic.public_state(state, user_id, players) if state else {}
    return {'game': game, 'players': players}

@app.post('/uno/games/{code}/join')
async def uno_join(code: str, user_id: int = Query(...)):
    game = database.get_uno_game(code)
    if not game: raise HTTPException(404, 'Игра не найдена')
    if game['status'] != 'waiting': raise HTTPException(400, 'Уже началась')
    players = database.get_uno_players(game['id'])
    if any(p['user_id'] == user_id for p in players):
        return {'game': game, 'players': players}
    if len(players) >= game['max_players']: raise HTTPException(400, 'Все места заняты')
    database.join_uno_game(game['id'], user_id, len(players))
    players = database.get_uno_players(game['id'])
    await uno_manager.broadcast(code, {'type': 'player_joined',
        'players': [{'user_id': p['user_id'], 'display_name': p['display_name'], 'seat': p['seat']} for p in players]})
    if len(players) == game['max_players']:
        state = uno_logic.init_game([p['user_id'] for p in players])
        database.save_uno_state(code, state, status='active')
        game = database.get_uno_game(code)
        await _card_broadcast_state(uno_manager, code, game, players, uno_logic)
    return {'game': database.get_uno_game(code), 'players': players}

@app.post('/uno/games/{code}/start')
async def uno_start(code: str, user_id: int = Query(...)):
    game = database.get_uno_game(code)
    if not game: raise HTTPException(404)
    if game['created_by'] != user_id: raise HTTPException(403)
    players = database.get_uno_players(game['id'])
    if len(players) < 2: raise HTTPException(400, 'Нужно минимум 2 игрока')
    state = uno_logic.init_game([p['user_id'] for p in players])
    database.save_uno_state(code, state, status='active')
    game = database.get_uno_game(code)
    await _card_broadcast_state(uno_manager, code, game, players, uno_logic)
    return {'ok': True}

@app.websocket('/uno/ws/{code}')
async def uno_ws(websocket: WebSocket, code: str, user_id: int = Query(default=0)):
    await uno_manager.connect(websocket, code)
    websocket._uid = user_id
    import json as _j

    game = database.get_uno_game(code)
    players = database.get_uno_players(game['id']) if game else []
    if game:
        state = game.get('state') or {}
        if isinstance(state, str): state = _j.loads(state)
        game['state'] = state
        if state:
            view = uno_logic.public_state(state, user_id, players)
            view.update({'my_hand': state.get('hands', {}).get(str(user_id), []),
                         'game_status': game['status'], 'code': code})
            await uno_manager.send_to(websocket, {'type': 'state', 'state': view})
        else:
            await uno_manager.send_to(websocket, {'type': 'lobby', 'game': {k: v for k, v in game.items() if k != 'state'},
                'players': [{'user_id': p['user_id'], 'display_name': p['display_name'], 'seat': p['seat']} for p in players]})
    try:
        while True:
            data = await websocket.receive_json()
            msg = data.get('type')
            game = database.get_uno_game(code)
            players = database.get_uno_players(game['id']) if game else []
            if not game: continue
            state = game.get('state') or {}
            if isinstance(state, str): state = _j.loads(state)
            err = None; ns = state
            if msg == 'play':    ns, err = uno_logic.do_play(state, user_id, data['card'], data.get('color'))
            elif msg == 'color': ns, err = uno_logic.do_choose_color(state, user_id, data['color'])
            elif msg == 'draw':  ns, err = uno_logic.do_draw(state, user_id)
            elif msg == 'uno':   ns, err = uno_logic.do_say_uno(state, user_id)
            elif msg == 'ping':  await uno_manager.send_to(websocket, {'type':'pong'}); continue
            if err: await uno_manager.send_to(websocket, {'type': 'error', 'message': err}); continue
            status = 'finished' if ns.get('phase') == 'finished' else 'active'
            database.save_uno_state(code, ns, status=status)
            game['state'] = ns
            await _card_broadcast_state(uno_manager, code, game, players, uno_logic)
            if ns.get('phase') == 'finished':
                w = ns.get('winner'); wn = next((p['display_name'] for p in players if p['user_id']==w), '?')
                await uno_manager.broadcast(code, {'type': 'game_over', 'winner_id': w, 'winner_name': wn})
    except WebSocketDisconnect:
        uno_manager.disconnect(websocket, code)


# ── 101 ────────────────────────────────────────────────────────────────────────

@app.post('/game101/games')
def g101_create(req: CardGameCreateReq, user_id: int = Query(...)):
    if not (2 <= req.max_players <= 6): raise HTTPException(400, 'max_players 2–6')
    code = _gen_code()
    for _ in range(10):
        if not database.get_game101(code): break
        code = _gen_code()
    game = database.create_game101(code, user_id, req.max_players)
    return {'game': game, 'players': database.get_game101_players(game['id'])}

@app.get('/game101/games/{code}')
def g101_get(code: str, user_id: int = Query(default=0)):
    game = database.get_game101(code)
    if not game: raise HTTPException(404)
    import json as _j
    state = game.get('state') or {}
    if isinstance(state, str): state = _j.loads(state)
    players = database.get_game101_players(game['id'])
    # Не отдаём колоду и чужие руки — только публичное представление
    game['state'] = game101_logic.public_state(state, user_id, players) if state else {}
    return {'game': game, 'players': players}

@app.post('/game101/games/{code}/join')
async def g101_join(code: str, user_id: int = Query(...)):
    game = database.get_game101(code)
    if not game: raise HTTPException(404)
    if game['status'] != 'waiting': raise HTTPException(400, 'Уже началась')
    players = database.get_game101_players(game['id'])
    if any(p['user_id'] == user_id for p in players):
        return {'game': game, 'players': players}
    if len(players) >= game['max_players']: raise HTTPException(400, 'Все места заняты')
    database.join_game101(game['id'], user_id, len(players))
    players = database.get_game101_players(game['id'])
    await g101_manager.broadcast(code, {'type': 'player_joined',
        'players': [{'user_id': p['user_id'], 'display_name': p['display_name'], 'seat': p['seat']} for p in players]})
    if len(players) == game['max_players']:
        state = game101_logic.init_game([p['user_id'] for p in players])
        database.save_game101_state(code, state, status='active')
        game = database.get_game101(code)
        await _card_broadcast_state(g101_manager, code, game, players, game101_logic)
    return {'game': database.get_game101(code), 'players': players}

@app.post('/game101/games/{code}/start')
async def g101_start(code: str, user_id: int = Query(...)):
    game = database.get_game101(code)
    if not game: raise HTTPException(404)
    if game['created_by'] != user_id: raise HTTPException(403)
    players = database.get_game101_players(game['id'])
    if len(players) < 2: raise HTTPException(400, 'Нужно минимум 2 игрока')
    state = game101_logic.init_game([p['user_id'] for p in players])
    database.save_game101_state(code, state, status='active')
    game = database.get_game101(code)
    await _card_broadcast_state(g101_manager, code, game, players, game101_logic)
    return {'ok': True}

@app.websocket('/game101/ws/{code}')
async def g101_ws(websocket: WebSocket, code: str, user_id: int = Query(default=0)):
    await g101_manager.connect(websocket, code)
    websocket._uid = user_id
    import json as _j

    game = database.get_game101(code)
    players = database.get_game101_players(game['id']) if game else []
    if game:
        state = game.get('state') or {}
        if isinstance(state, str): state = _j.loads(state)
        game['state'] = state
        if state:
            view = game101_logic.public_state(state, user_id, players)
            view.update({'my_hand': state.get('hands', {}).get(str(user_id), []),
                         'game_status': game['status'], 'code': code})
            await g101_manager.send_to(websocket, {'type': 'state', 'state': view})
        else:
            await g101_manager.send_to(websocket, {'type': 'lobby', 'game': {k: v for k, v in game.items() if k != 'state'},
                'players': [{'user_id': p['user_id'], 'display_name': p['display_name'], 'seat': p['seat']} for p in players]})
    try:
        while True:
            data = await websocket.receive_json()
            msg = data.get('type')
            game = database.get_game101(code)
            players = database.get_game101_players(game['id']) if game else []
            if not game: continue
            state = game.get('state') or {}
            if isinstance(state, str): state = _j.loads(state)
            err = None; ns = state
            if   msg == 'play':       ns, err = game101_logic.do_play(state, user_id, data['card'], data.get('suit'))
            elif msg == 'choose_suit':ns, err = game101_logic.do_choose_suit(state, user_id, data['suit'])
            elif msg == 'draw_one':
                ns, covered, err = game101_logic.do_draw_one(state, user_id)
                if not err:
                    status = 'finished' if ns.get('phase') == 'finished' else 'active'
                    database.save_game101_state(code, ns, status=status)
                    game['state'] = ns
                    await _card_broadcast_state(g101_manager, code, game, players, game101_logic)
                    if not covered:
                        await g101_manager.send_to(websocket, {'type': 'draw_continue'})
                    continue
            elif msg == 'draw_pass':  ns, err = game101_logic.do_draw_pass(state, user_id)
            elif msg == 'new_round':
                if state.get('phase') == 'finished_round':
                    ns = game101_logic.start_new_round(state)
                else: continue
            elif msg == 'ping': await g101_manager.send_to(websocket, {'type':'pong'}); continue
            if err: await g101_manager.send_to(websocket, {'type': 'error', 'message': err}); continue
            fin = ns.get('phase') in ('finished', 'finished_round')
            status = 'finished' if ns.get('phase') == 'finished' else ('active' if not fin else 'active')
            database.save_game101_state(code, ns, status=status)
            game['state'] = ns
            await _card_broadcast_state(g101_manager, code, game, players, game101_logic)
            if ns.get('phase') == 'finished':
                loser = ns.get('loser'); ln = next((p['display_name'] for p in players if p['user_id']==loser),'?')
                w = ns.get('winner'); wn = next((p['display_name'] for p in players if p['user_id']==w),'?')
                await g101_manager.broadcast(code, {'type': 'game_over', 'loser_id': loser, 'loser_name': ln,
                                                     'winner_id': w, 'winner_name': wn, 'scores': ns.get('scores',{})})
            elif ns.get('phase') == 'finished_round':
                w = ns.get('winner'); wn = next((p['display_name'] for p in players if p['user_id']==w),'?')
                await g101_manager.broadcast(code, {'type': 'round_over', 'winner_id': w, 'winner_name': wn, 'scores': ns.get('scores',{})})
    except WebSocketDisconnect:
        g101_manager.disconnect(websocket, code)


import pathlib
_frontend = pathlib.Path(__file__).parent.parent / "frontend"
if _frontend.exists():
    app.mount("/", StaticFiles(directory=str(_frontend), html=True), name="frontend")
