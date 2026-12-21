#!/usr/bin/env python3
"""Collect public-domain paintings from the Met Museum Open Access API.

Only objects with isPublicDomain=true are kept. Every image is saved together
with its title, artist, date and source URL in content/human/catalog.json.

    python3 scripts/fetch_human.py --per-category 1            # 10-image smoke test
    python3 scripts/fetch_human.py --per-category 30           # MVP: 300 images
    python3 scripts/fetch_human.py --categories portrait,flowers --per-category 40

The run is resumable: objects already in the catalog are skipped, and each
category is only topped up to --per-category.
"""
from __future__ import annotations

import argparse
import io
import json
import sys
import time
from pathlib import Path

import requests
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from categories import CATEGORIES  # noqa: E402

API = "https://collectionapi.metmuseum.org/public/collection"
SEARCH = f"{API}/v1.1/search"   # v1 search was retired on 2026-10-01
OBJECT = f"{API}/v1/objects"
# European Paintings, The American Wing, Robert Lehman Collection
DEPARTMENTS = [11, 1, 15]
MAX_SIDE = 1024
MIN_SIDE = 700          # reject originals too small to look good on screen
MIN_SATURATION = 14   # 0-255; below this the scan is a black-and-white photo
MAX_ASPECT = 1.6        # the game shows square tiles; skip very long/tall works
PAGE = 100
DELAY = 0.35         # seconds between requests; the Met throttles bursts with HTTP 403
LICENSE = "CC0 1.0 (The Met Open Access)"
# Keep the app's age rating low: skip nudes and graphic subjects.
EXCLUDE_TAGS = {"Female Nudes", "Male Nudes", "Nudes", "Nudity", "Crucifixion", "Death",
                "Martyrdom", "Battles", "Suicide", "Corpses", "Skulls"}

session = requests.Session()
session.headers["User-Agent"] = "content-pipeline/1.0"


class Blocked(RuntimeError):
    """The server keeps refusing us (HTTP 403/429); stop instead of hammering it."""


def get(url: str, **kw) -> requests.Response:
    """Polite GET: fixed delay between calls, long backoff when throttled."""
    waits = [5, 30, 90, 180]
    for attempt in range(len(waits) + 1):
        time.sleep(DELAY)
        try:
            r = session.get(url, timeout=60, **kw)
        except (requests.ConnectionError, requests.Timeout) as e:
            r, reason = None, str(e)
        else:
            if r.status_code not in (403, 429, 500, 502, 503, 504):
                return r
            reason = f"HTTP {r.status_code}"
        if attempt == len(waits):
            raise Blocked(f"{reason} from {url}")
        print(f"    {reason}; waiting {waits[attempt]}s", file=sys.stderr)
        time.sleep(waits[attempt])
    raise RuntimeError("unreachable")


def search_ids(query: str, department: int, tags_only: bool):
    """Yield object IDs for a query, following offset/limit pagination.

    tags_only limits the match to subject tags, which gives far fewer misses.
    """
    offset = 0
    while True:
        params = {
            "q": query, "hasImages": "true", "isPublicDomain": "true",
            "departmentId": department, "limit": PAGE, "offset": offset,
        }
        if tags_only:
            params["tags"] = "true"
        r = get(SEARCH, params=params)
        if r.status_code != 200:
            print(f"    search failed: HTTP {r.status_code} {r.text[:120]}", file=sys.stderr)
            return
        data = r.json()
        ids = data.get("objectIDs") or []
        yield from ids
        offset += len(ids)
        if not ids or offset >= (data.get("total") or 0):
            return


def accept(obj: dict, tags: set[str], forbid: set[str] = frozenset()) -> str | None:
    """Return None if the object qualifies, otherwise the reason it does not."""
    if not obj.get("isPublicDomain"):
        return "not public domain"
    if not obj.get("primaryImage"):
        return "no image"
    if "Paintings" not in (obj.get("classification") or ""):
        return "not a painting"
    obj_tags = {t["term"] for t in (obj.get("tags") or [])}
    if not obj_tags & tags:
        return "tag mismatch"
    if obj_tags & EXCLUDE_TAGS:
        return "excluded subject"
    if obj_tags & forbid:
        return "off-category subject"
    return None


def is_grayscale(img: Image.Image) -> bool:
    """True for black-and-white reproductions (mean saturation near zero)."""
    small = img.convert("RGB").resize((64, 64)).convert("HSV")
    saturation = small.getchannel("S")
    return sum(saturation.getdata()) / (64 * 64) < MIN_SATURATION


def has_flat_corners(img: Image.Image) -> bool:
    """True when two or more corners are a flat colour: a round or arched panel,
    or a photo that includes the frame and the wall behind it."""
    gray = img.convert("L")
    w, h = gray.size
    pw, ph = max(4, w // 16), max(4, h // 16)
    flat = 0
    for x, y in ((0, 0), (w - pw, 0), (0, h - ph), (w - pw, h - ph)):
        values = list(gray.crop((x, y, x + pw, y + ph)).getdata())
        mean = sum(values) / len(values)
        spread = (sum((v - mean) ** 2 for v in values) / len(values)) ** 0.5
        # Pure black (a mask around a round panel) or a pale wall or mount.
        # A dark painted background is flat too, but never this black.
        if spread < 3.0 and (mean < 6 or mean > 170):
            flat += 1
    return flat >= 2


def load_excluded() -> set[int]:
    path = Path(__file__).resolve().parent / "exclude_ids.txt"
    if not path.exists():
        return set()
    ids = set()
    for line in path.read_text().splitlines():
        line = line.split("#")[0].strip()
        if line:
            ids.add(int(line))
    return ids


def download_image(url: str) -> Image.Image | None:
    r = get(url)
    if r.status_code != 200:
        return None
    try:
        img = Image.open(io.BytesIO(r.content))
        img.load()
    except Exception:
        return None
    w, h = img.size
    if min(w, h) < MIN_SIDE or max(w, h) / min(w, h) > MAX_ASPECT:
        return None
    if is_grayscale(img) or has_flat_corners(img):
        return None
    img = img.convert("RGB")
    img.thumbnail((MAX_SIDE, MAX_SIDE), Image.LANCZOS)
    return img


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--per-category", type=int, default=30)
    ap.add_argument("--categories", default=",".join(c for c, v in CATEGORIES.items() if not v.get("curated")),
                    help="comma separated")
    ap.add_argument("--out", type=Path, default=Path(__file__).resolve().parent.parent / "content" / "human")
    args = ap.parse_args()

    wanted = [c.strip() for c in args.categories.split(",") if c.strip()]
    unknown = [c for c in wanted if c not in CATEGORIES or CATEGORIES[c].get("curated")]
    if unknown:
        ap.error(f"unknown or hand-curated categories: {unknown}")

    args.out.mkdir(parents=True, exist_ok=True)
    catalog_path = args.out / "catalog.json"
    catalog: list[dict] = json.loads(catalog_path.read_text()) if catalog_path.exists() else []
    # Drop entries whose file went missing so they are fetched again.
    catalog = [e for e in catalog if (args.out / e["file"]).exists()]
    excluded = load_excluded()
    for e in list(catalog):
        if CATEGORIES[e["category"]].get("curated"):
            continue  # hand-picked (fetch_cats.py); ink paintings would fail the colour check
        img = Image.open(args.out / e["file"])
        reason = ("hand-excluded" if e["id"] in excluded else
                  "black-and-white" if is_grayscale(img) else
                  "flat corners" if has_flat_corners(img) else None)
        if reason:
            print(f"  - dropping {e['file']} ({reason})")
            (args.out / e["file"]).unlink()
            catalog.remove(e)
    seen = {e["id"] for e in catalog}
    rejected: set[int] = set(excluded)

    def save():
        catalog.sort(key=lambda e: (e["category"], e["id"]))
        catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")

    try:
        collect(wanted, args, catalog, seen, rejected, save, excluded)
    except Blocked as e:
        save()
        print(f"stopped: {e}\nThe run is resumable; try again later.", file=sys.stderr)
        return 2

    save()
    print(f"catalog: {len(catalog)} images -> {catalog_path}")
    return 0


def collect(wanted, args, catalog, seen, rejected, save, excluded=frozenset()) -> None:
    for cat in wanted:
        spec = CATEGORIES[cat]
        have = sum(1 for e in catalog if e["category"] == cat)
        print(f"[{cat}] have {have}/{args.per_category}")
        (args.out / cat).mkdir(exist_ok=True)
        # Objects already turned down for this category, kept between runs so a
        # resumed run does not ask the API about them again. Delete the file after
        # changing the rules in categories.py.
        cache_path = args.out / f".rejected-{cat}.json"
        if cache_path.exists():
            rejected.update(json.loads(cache_path.read_text()))
        cat_rejected: set[int] = set(json.loads(cache_path.read_text())) if cache_path.exists() else set()

        def reject(oid: int) -> None:
            rejected.add(oid)
            cat_rejected.add(oid)
            if len(cat_rejected) % 20 == 0:
                cache_path.write_text(json.dumps(sorted(cat_rejected)))
        done = have >= args.per_category
        # Tag searches first (precise), then free-text queries to fill up.
        searches = [(t, True) for t in sorted(spec["tags"])] + [(q, False) for q in spec["queries"]]
        for query, tags_only in searches:
            if done:
                break
            for dept in DEPARTMENTS:
                if done:
                    break
                for oid in search_ids(query, dept, tags_only):
                    if oid in seen or oid in excluded or oid in cat_rejected:
                        continue
                    r = get(f"{OBJECT}/{oid}")
                    if r.status_code != 200:
                        reject(oid)
                        continue
                    obj = r.json()
                    if accept(obj, spec["tags"], spec.get("forbid", frozenset())):
                        reject(oid)
                        continue
                    img = download_image(obj["primaryImage"])
                    if img is None:
                        reject(oid)
                        continue
                    rel = f"{cat}/{oid}.jpg"
                    img.save(args.out / rel, "JPEG", quality=85, optimize=True)
                    catalog.append({
                        "id": oid,
                        "category": cat,
                        "file": rel,
                        "title": obj.get("title") or "Untitled",
                        "artist": obj.get("artistDisplayName") or "Unknown",
                        "artistBio": obj.get("artistDisplayBio") or "",
                        "date": obj.get("objectDate") or "",
                        "medium": obj.get("medium") or "",
                        "department": obj.get("department") or "",
                        "creditLine": obj.get("creditLine") or "",
                        "sourceURL": obj.get("objectURL") or f"https://www.metmuseum.org/art/collection/search/{oid}",
                        "imageURL": obj["primaryImage"],
                        "license": LICENSE,
                        "width": img.width,
                        "height": img.height,
                    })
                    seen.add(oid)
                    have += 1
                    save()
                    print(f"  + {oid} {obj.get('artistDisplayName') or 'Unknown'}: {obj.get('title')}"[:110])
                    if have >= args.per_category:
                        done = True
                        break
        cache_path.write_text(json.dumps(sorted(cat_rejected)))
        if not done:
            print(f"  ! only {have} found for {cat}", file=sys.stderr)


if __name__ == "__main__":
    sys.exit(main())
