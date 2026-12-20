#!/usr/bin/env python3
"""Bundle 3 human paintings + 1 AI image of the same category into rounds.

Inputs
  content/human/catalog.json   written by fetch_human.py
  ai/<category>/*.{jpg,png,webp,heic}   AI images, added by hand
  ai/hints.json (optional)     {"portrait/foo.png": {"ko": "...", "en": "..."}}
                               a plain string is used for both languages

Output (default SpotTheAI/Resources/Content)
  rounds.json
  images/h_<metID>.jpg, images/a_<hash>.jpg   (longest side <= 1024px)

    python3 scripts/build_rounds.py
    python3 scripts/build_rounds.py --placeholder-ai   # fill missing AI images
                                                       # with marked dummies (dev only)

Rounds are deterministic for a given --seed and set of inputs.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import random
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from categories import CATEGORIES, DEFAULT_HINTS  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
MAX_SIDE = 1024
AI_EXT = {".jpg", ".jpeg", ".png", ".webp", ".heic", ".tif", ".tiff", ".bmp"}


def save_resized(src: Path, dst: Path) -> None:
    img = Image.open(src).convert("RGB")
    img.thumbnail((MAX_SIDE, MAX_SIDE), Image.LANCZOS)
    img.save(dst, "JPEG", quality=85, optimize=True)


def make_placeholder(dst: Path, category: str, n: int) -> None:
    """Obviously fake stand-in so the app is playable before real AI art exists."""
    rng = random.Random(f"{category}-{n}")
    img = Image.new("RGB", (MAX_SIDE, MAX_SIDE), tuple(rng.randrange(40, 120) for _ in range(3)))
    d = ImageDraw.Draw(img)
    for _ in range(40):
        x, y, r = rng.randrange(MAX_SIDE), rng.randrange(MAX_SIDE), rng.randrange(60, 260)
        d.ellipse((x - r, y - r, x + r, y + r), fill=tuple(rng.randrange(256) for _ in range(3)))
    img = img.filter(ImageFilter.GaussianBlur(40))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 440, MAX_SIDE, 584), fill=(0, 0, 0))
    d.text((MAX_SIDE // 2, 512), f"AI PLACEHOLDER\n{category} #{n}", fill=(255, 255, 255),
           anchor="mm", align="center", font_size=48)
    img.save(dst, "JPEG", quality=80)


def normalize_hint(value, category: str) -> dict:
    if isinstance(value, str) and value.strip():
        return {"ko": value, "en": value}
    if isinstance(value, dict) and (value.get("ko") or value.get("en")):
        return {"ko": value.get("ko") or value["en"], "en": value.get("en") or value["ko"]}
    return DEFAULT_HINTS[category]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--human", type=Path, default=ROOT / "content" / "human")
    ap.add_argument("--ai", type=Path, default=ROOT / "ai")
    ap.add_argument("--out", type=Path, default=ROOT / "SpotTheAI" / "Resources" / "Content")
    ap.add_argument("--seed", type=int, default=20260101)
    ap.add_argument("--placeholder-ai", action="store_true",
                    help="generate marked dummy AI images where real ones are missing (dev only)")
    args = ap.parse_args()

    catalog_path = args.human / "catalog.json"
    if not catalog_path.exists():
        print(f"missing {catalog_path}; run fetch_human.py first", file=sys.stderr)
        return 1
    catalog = json.loads(catalog_path.read_text())
    hints_path = args.ai / "hints.json"
    hints = json.loads(hints_path.read_text()) if hints_path.exists() else {}

    images_out = args.out / "images"
    if images_out.exists():
        shutil.rmtree(images_out)
    images_out.mkdir(parents=True)

    rounds, placeholders, unused_ai, unused_human = [], 0, 0, 0
    for cat in CATEGORIES:
        rng = random.Random(f"{args.seed}-{cat}")
        humans = sorted((e for e in catalog if e["category"] == cat), key=lambda e: e["id"])
        humans = [e for e in humans if (args.human / e["file"]).exists()]
        rng.shuffle(humans)
        cat_dir = args.ai / cat
        ai_files = sorted(p for p in cat_dir.iterdir() if p.suffix.lower() in AI_EXT) if cat_dir.is_dir() else []
        rng.shuffle(ai_files)

        possible = len(humans) // 3
        n_rounds = possible if args.placeholder_ai else min(possible, len(ai_files))
        unused_ai += max(0, len(ai_files) - n_rounds)
        unused_human += len(humans) - n_rounds * 3

        for i in range(n_rounds):
            images = []
            for e in humans[i * 3:i * 3 + 3]:
                name = f"h_{e['id']}.jpg"
                shutil.copyfile(args.human / e["file"], images_out / name)
                images.append({
                    "file": name, "isAI": False,
                    "title": e["title"], "artist": e["artist"], "date": e["date"],
                    "sourceURL": e["sourceURL"],
                })
            entry = {"isAI": True}
            if i < len(ai_files):
                src = ai_files[i]
                digest = hashlib.sha1(src.read_bytes()).hexdigest()[:12]
                name = f"a_{digest}.jpg"
                save_resized(src, images_out / name)
                hint = normalize_hint(hints.get(f"{cat}/{src.name}"), cat)
            else:
                name = f"a_placeholder_{cat}_{i + 1:03d}.jpg"
                make_placeholder(images_out / name, cat, i + 1)
                hint = DEFAULT_HINTS[cat]
                entry["placeholder"] = True
                placeholders += 1
            entry["file"] = name
            images.append(entry)
            rounds.append({
                "id": f"{cat}-{i + 1:03d}",
                "category": cat,
                "hint": hint,
                "images": images,
            })
        print(f"[{cat}] human {len(humans)}, ai {len(ai_files)} -> {n_rounds} rounds")

    doc = {
        "version": 1,
        "categories": {k: {"ko": v["ko"], "en": v["en"]} for k, v in CATEGORIES.items()},
        "rounds": rounds,
    }
    (args.out / "rounds.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n")
    print(f"{len(rounds)} rounds -> {args.out / 'rounds.json'}")
    if placeholders:
        print(f"WARNING: {placeholders} rounds use placeholder AI images; do not ship this build", file=sys.stderr)
    if unused_ai or unused_human:
        print(f"unused: {unused_human} human, {unused_ai} ai images")
    return 0


if __name__ == "__main__":
    sys.exit(main())
