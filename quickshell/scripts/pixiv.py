"""Pixiv gallery worker. One request per invocation, newline-delimited JSON output."""

import concurrent.futures
import getpass
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from urllib.parse import parse_qs, quote, urlsplit

import requests
from PIL import Image

HOME = Path.home()
CACHE = Path(os.getenv("XDG_CACHE_HOME") or HOME / ".cache") / "dynamic-you/pixiv"
STATE = Path(os.getenv("XDG_DATA_HOME") or HOME / ".local/share") / "dynamic-you/pixiv"
LIBRARY = HOME / "Pictures/Wallpapers"
SITE = "https://www.pixiv.net/"
HEADERS = {"Referer": SITE, "User-Agent": "DynamicYou-PixivGallery/1.0"}
SERVICE = "dynamic-you-pixiv"
LIMIT = 12


class Notice(Exception):
    pass


def emit(**data):
    print(json.dumps(data, ensure_ascii=False), flush=True)


def atomic(path, data):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    os.replace(tmp.name, path)


def get(url, **options):
    # Retry one interrupted read or transient gateway failure. Never repeat a
    # write, authentication request, or a rate-limited request.
    try:
        response = requests.get(url, **options)
    except (requests.Timeout, requests.ConnectionError):
        pass
    else:
        if response.status_code not in (502, 503, 504):
            return response
        response.close()
    time.sleep(0.35)
    return requests.get(url, **options)


def fetch(path, params=None, ttl=600, refresh=False):
    url = SITE + path
    digest = hashlib.sha256(
        (url + json.dumps(params, sort_keys=True)).encode()
    ).hexdigest()
    cache = CACHE / (digest + ".json")
    try:
        if not refresh and time.time() - cache.stat().st_mtime < ttl:
            return json.loads(cache.read_bytes())
    except (OSError, ValueError):
        pass
    response = get(url, params=params, headers=HEADERS, timeout=(4, 9))
    response.raise_for_status()
    data = response.json()
    if data.get("error"):
        raise Notice("Pixiv could not show this work or search. Try another.")
    body = data.get("body", data)
    atomic(cache, json.dumps(body).encode())
    return body


def image(url, dest):
    parts = urlsplit(url)
    if parts.scheme != "https" or parts.netloc != "i.pximg.net":
        raise Notice("No image available from Pixiv.")
    if dest.is_file() and dest.stat().st_size:
        return dest
    dest.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    thumbnail = dest.name.endswith("-thumb.jpg")
    with get(
        url, headers=HEADERS, timeout=(3, 4) if thumbnail else (5, 20), stream=True, allow_redirects=False
    ) as response:
        response.raise_for_status()
        if not response.headers.get("Content-Type", "").startswith("image/"):
            raise Notice("Pixiv did not return an image.")
        with tempfile.NamedTemporaryFile(dir=dest.parent, delete=False) as tmp:
            try:
                for chunk in response.iter_content(65536):
                    tmp.write(chunk)
                    if tmp.tell() > 80 * 1024 * 1024:
                        raise Notice("Image exceeds the 80 MB download limit.")
                tmp.flush()
                with Image.open(tmp.name) as check:
                    check.verify()
                os.replace(tmp.name, dest)
            finally:
                Path(tmp.name).unlink(missing_ok=True)
    return dest


def prune():
    files = []
    for f in CACHE.glob("*"):
        if f.suffix not in (".jpg", ".json"):
            continue
        try:
            stat = f.stat()
            if f.is_file():
                files.append((stat.st_mtime, stat.st_size, f))
        except FileNotFoundError:
            continue
    used = 0
    for stamp, size, f in sorted(files, reverse=True):
        used += size
        if used > 256 * 1024 * 1024 or time.time() - stamp > 7 * 86400:
            f.unlink(missing_ok=True)


def number(value):
    if not re.fullmatch(r"[1-9][0-9]{0,11}", str(value)):
        raise Notice("Enter a valid Pixiv ID.")
    return str(value)


def normalize(row):
    if (
        not isinstance(row, dict)
        or row.get("xRestrict") != 0
        or row.get("sl") not in (0, 1, 2)
        or row.get("illustType") != 0
        or row.get("isMasked")
        or row.get("isUnlisted")
    ):
        return None
    tags = row.get("tags", [])
    if isinstance(tags, dict):
        tags = [tag["tag"] for tag in tags["tags"]]
    urls = row.get("urls") or {}
    return {
        "id": number(row["id"]),
        "title": row["title"],
        "artist": row["userName"],
        "user": number(row["userId"]),
        "width": row["width"],
        "height": row["height"],
        "count": row["pageCount"],
        "tags": tags[:12],
        "ai": row.get("aiType") == 2,
        "url": urls.get("small") or row.get("url"),
    }


def detail(ident):
    result = normalize(fetch("ajax/illust/" + number(ident)))
    if not result:
        raise Notice("This work is unavailable in the general-audience gallery.")
    return result


def thumb(work):
    url = work["url"]
    if not url:
        return ""
    large = re.sub(r"/c/[^/]+/img-master/", "/c/600x1200_90_webp/img-master/", url)
    large = large.replace("_square1200.", "_master1200.")
    path = CACHE / (work["id"] + "-thumb.jpg")
    for src in dict.fromkeys([large, url]):
        try:
            return image(src, path).as_uri()
        except (requests.RequestException, Notice, OSError):
            continue
    return ""


def matches(work, opts):
    w, h = work["width"], work["height"]
    shape = opts.get("shape")
    if shape == "Desktop" and (
        w < h or w < opts.get("minWidth", 1920) or h < opts.get("minHeight", 1080)
    ):
        return False
    if shape == "Wide" and w <= h or shape == "Tall" and h <= w:
        return False
    return not (opts.get("hideAI") and work["ai"])


def favorites():
    path = STATE / "favorites.json"
    return json.loads(path.read_bytes()) if path.exists() else []


def account():
    import keyring
    from pixivpy3 import AppPixivAPI

    token = keyring.get_password(SERVICE, "refresh")
    if not token:
        raise Notice("Open the account menu and connect Pixiv first.")
    try:
        api = AppPixivAPI(timeout=15)
        api.auth(refresh_token=token)
        if api.refresh_token and api.refresh_token != token:
            keyring.set_password(SERVICE, "refresh", api.refresh_token)
        return api
    except Exception:  # noqa: BLE001 - OAuth errors may contain credentials
        raise Notice("Pixiv sign-in failed. Reconnect your account.")


def account_feed(opts):
    api = account()
    mode = opts["mode"]
    cursor = opts.get("cursor") or {}
    if mode == "Following":
        data = api.illust_follow(offset=cursor.get("offset"))
    elif mode == "Bookmarks":
        data = api.user_bookmarks_illust(
            api.user_id,
            restrict="private",
            max_bookmark_id=cursor.get("max_bookmark_id"),
        )
    else:
        data = api.illust_recommended(offset=cursor.get("offset"))
    if not data or "illusts" not in data:
        raise Notice("Pixiv could not load your feed.")
    rows = []
    for item in data.illusts:
        if (
            item.type != "illust"
            or item.x_restrict != 0
            or item.sanity_level not in (0, 1, 2)
        ):
            continue
        rows.append(
            {
                "id": str(item.id),
                "title": item.title,
                "artist": item.user.name,
                "user": str(item.user.id),
                "width": item.width,
                "height": item.height,
                "count": item.page_count,
                "tags": [t.name for t in item.tags[:12]],
                "ai": item.illust_ai_type == 2,
                "url": item.image_urls.medium,
            }
        )
    query = parse_qs(urlsplit(data.next_url or "").query)
    return rows, {
        k: v[0] for k, v in query.items() if k in ("offset", "max_bookmark_id")
    }


def related(opts):
    ident = number(opts["id"])
    seen = {ident}
    rows = []

    def collect(batch):
        for row in batch:
            try:
                work = normalize(row)
                if work and work["id"] not in seen and matches(work, opts):
                    seen.add(work["id"])
                    rows.append(work)
            except (KeyError, TypeError, Notice):
                continue

    data = fetch(f"ajax/illust/{ident}/recommend/init", {"limit": 100})
    collect(data.get("illusts", []))
    native = len(rows)
    if native < 36:
        try:
            source = detail(ident)
            tags = [t for t in source["tags"] if t not in
                    ("オリジナル", "創作", "original", "イラスト", "女の子", "男の子", "背景")
                    and not re.search(r"\d+users入り", t)]
            for word in (tags or source["tags"])[:2]:
                if len(rows) >= 48:
                    break
                params = {"word": word, "mode": "safe", "type": "illust",
                          "p": 1, "order": "date_d"}
                if opts.get("hideAI"):
                    params["ai_type"] = 1
                result = fetch("ajax/search/artworks/" + quote(word, safe=""), params)
                collect(result["illustManga"]["data"])
            # Keep native order, then prefer works sharing several tags.
            original = set(source["tags"])
            rows[native:] = sorted(rows[native:], key=lambda w: len(original.intersection(w["tags"])), reverse=True)
        except (Notice, requests.RequestException, KeyError, TypeError, OSError):
            if not rows:
                raise
    emit(works=rows[:60], source=ident)


def page_file(opts):
    # Only cache public feeds. Binding the snapshot to its filters prevents
    # a restored page from silently ignoring a new size or AI preference.
    if opts["mode"] not in ("Search", "Discover", "Ranking", "Artist"):
        return None
    keys = ("mode", "query", "page", "shape", "hideAI", "period", "minWidth", "minHeight")
    key = hashlib.sha256(json.dumps([opts.get(k) for k in keys]).encode()).hexdigest()
    return CACHE / ("page-" + key + ".json")


def browse(opts):
    mode, page = opts["mode"], int(number(opts["page"]))
    query = opts.get("query", "").strip()
    local = favorites()
    snapshot = page_file(opts)
    refresh = bool(opts.get("refresh"))
    if opts.get("resume") and snapshot and snapshot.exists():
        try:
            restored = json.loads(snapshot.read_bytes())
            rows = restored["works"]
            more = restored["more"]
        except (OSError, ValueError, KeyError, TypeError):
            pass
        else:
            stream_works(rows, more, local)
            return
    if mode == "Artists":
        data = account().search_user(query.lstrip("@"), offset=(page - 1) * 30)
        if not data or "user_previews" not in data:
            raise Notice("Could not find artists. Try @ followed by a Pixiv artist ID.")
        artists = [
            {
                "name": item.user.name,
                "user": str(item.user.id),
                "handle": item.user.account,
            }
            for item in data.user_previews
        ]
        emit(works=artists, more=bool(data.next_url))
        return
    if mode in ("For you", "Following", "Bookmarks"):
        rows, more = account_feed(opts)
    elif mode == "Saved":
        rows, more = local, False
    elif mode == "Ranking":
        period = opts["period"].lower()
        if period not in ("daily", "weekly", "monthly"):
            raise Notice("Choose a ranking period.")
        start = (page - 1) * LIMIT
        rows = []
        more = True
        while len(rows) < LIMIT and more:
            block, offset = divmod(start, 50)
            result = fetch(
                "ranking.php",
                {"content": "illust", "mode": period, "format": "json", "p": block + 1}, refresh=refresh,
            )
            batch = result["contents"][offset : offset + LIMIT - len(rows)]
            if not batch:
                more = False
                break
            rows.extend(batch)
            start += len(batch)
            more = (
                bool(result.get("next"))
                or start % 50 != 0
                and start % 50 < len(result["contents"])
            )
        # Ranking entries lack the age classification. Check details before display.
        rows = [
            detail_or_none(row["illust_id"]) for row in rows if not row.get("is_masked")
        ]
    elif mode == "Artist":
        ident = number(query)
        ids = sorted(
            (fetch(f"ajax/user/{ident}/profile/all", refresh=refresh)["illusts"] or {}),
            key=int,
            reverse=True,
        )
        batch = ids[(page - 1) * LIMIT : page * LIMIT]
        works = (
            fetch(
                f"ajax/user/{ident}/profile/illusts",
                {"ids[]": batch, "work_category": "illust", "is_first_page": 1},
            )["works"]
            if batch
            else {}
        )
        rows = [normalize(works[i]) for i in batch if i in works]
        more = len(ids) > page * LIMIT
    elif query.isdecimal() or "/artworks/" in query:
        rows, more = [detail(query.split("/artworks/")[-1].split("?")[0])], False
    else:
        word = query or "風景"
        params = {
            "word": word,
            "mode": "safe",
            "type": "illust",
            "p": page,
            "order": "date_d",
        }
        if opts.get("hideAI"):
            params["ai_type"] = 1
        result = fetch("ajax/search/artworks/" + quote(word, safe=""), params, refresh=refresh)[
            "illustManga"
        ]
        rows = [normalize(row) for row in result["data"]]
        more = page * 60 < result["total"]
    direct = mode == "Search" and (query.isdecimal() or "/artworks/" in query)
    rows = [w for w in rows if w and (direct or matches(w, opts))]
    if mode == "Saved":
        more = page * LIMIT < len(rows)
        rows = rows[(page - 1) * LIMIT : page * LIMIT]
    if snapshot and rows:
        atomic(snapshot, json.dumps({"works": rows, "more": more}).encode())
    stream_works(rows, more, local)


def stream_works(rows, more, local):
    saved = {w["id"] for w in local}
    emit(works=[dict(w, saved=w["id"] in saved) for w in rows], more=more)
    stream_thumbs(rows)


def stream_thumbs(rows):
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        jobs = {pool.submit(thumb, w): w["id"] for w in rows}
        for job in concurrent.futures.as_completed(jobs):
            try:
                result = job.result()
            except (ValueError, OSError, TypeError, KeyError, Notice):
                result = ""
            emit(thumb=result, id=jobs[job])


def detail_or_none(ident):
    try:
        return detail(ident)
    except Notice:
        return None


def run(opts):
    action = opts["action"]
    if action == "thumbs":
        stream_thumbs([{"id": number(row["id"]), "url": row["url"]}
                       for row in opts["rows"][:10]])
        return
    if action == "related":
        related(opts)
        return
    if action == "browse":
        prune()
        browse(opts)
        return
    ident = number(opts["id"])
    if action == "favorite":
        items = favorites()
        adding = not any(w["id"] == ident for w in items)
        if adding:
            items.insert(0, detail(ident))
        else:
            items = [w for w in items if w["id"] != ident]
        atomic(STATE / "favorites.json", json.dumps(items).encode())
        emit(saved=adding, id=ident)
        return
    work = detail(ident)
    if action == "preview":
        emit(work=dict(work, saved=any(w["id"] == ident for w in favorites())))
    if action == "bookmark":
        result = account().illust_bookmark_add(ident, restrict="private")
        if result is None or "error" in result:
            raise Notice("Pixiv could not save the bookmark.")
        emit(status="Private bookmark saved")
        return
    index = int(opts.get("index", 0))
    pages = fetch("ajax/illust/" + ident + "/pages")
    if not 0 <= index < len(pages):
        raise Notice("This image is no longer available.")
    urls = pages[index]["urls"]
    name = f"pixiv-{ident}_p{index}"
    if action == "preview":
        path = image(urls["regular"], CACHE / (name + ".jpg"))
        emit(preview=path.as_uri(), id=ident, index=index)
    elif action in ("apply", "download"):
        ext = Path(urlsplit(urls["original"]).path).suffix.lower()
        if ext not in (".png", ".jpg", ".jpeg", ".webp"):
            raise Notice("Unsupported image format.")
        folder = str(opts.get("folder") or "").strip()
        allowed_folders = {
            "Abyss",
            "Afterglow",
            "Crimson",
            "Frost",
            "Solstice",
            "Verdant",
            "Pixiv",
        }
        if folder:
            if folder not in allowed_folders:
                raise Notice("Invalid theme folder.")
            target_dir = LIBRARY / folder
        else:
            target_dir = LIBRARY
        target_dir.mkdir(parents=True, exist_ok=True)
        path = image(urls["original"], target_dir / (name + ext))
        if action == "apply":
            trans = ""
            trans_file = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config")) / "active-theme/wallpaper-transition.txt"
            try:
                trans = trans_file.read_text(encoding="utf-8").strip()
            except OSError:
                pass
            script = Path(__file__).with_name("apply_wallpaper.sh")
            if subprocess.run(
                ["bash", script, path, trans], capture_output=True, check=False
            ).returncode:
                raise Notice("Saved, but the wallpaper could not be applied.")
        label = folder or "Pictures/Wallpapers"
        emit(
            status=f"Saved & applied ({label})"
            if action == "apply"
            else f"Saved to {label}",
            **({"savedFolder": folder} if folder else {}),
        )


if __name__ == "__main__":
    try:
        if sys.argv[1] in ("connect", "disconnect"):
            import keyring

            if sys.argv[1] == "connect":
                from pixivpy3 import AppPixivAPI

                token = getpass.getpass("Pixiv refresh token (hidden): ").strip()
                if not token:
                    raise Notice("No token entered.")
                api = AppPixivAPI(timeout=15)
                api.auth(refresh_token=token)
                keyring.set_password(SERVICE, "refresh", api.refresh_token or token)
                print("Pixiv account connected.")
            else:
                keyring.delete_password(SERVICE, "refresh")
                print("Pixiv account disconnected.")
        else:
            run(json.loads(sys.argv[1]))
    except Notice as exc:
        emit(error=str(exc))
    except requests.HTTPError as exc:
        emit(
            error="Pixiv rate limit reached. Try later."
            if exc.response.status_code == 429
            else "Pixiv could not return this image or page."
        )
    except requests.RequestException:
        emit(error="Cannot reach Pixiv. Check your connection.")
    except Exception:  # noqa: BLE001 - keep API credentials out of shell logs
        emit(error="Pixiv request failed. Check account setup or try again.")
