#!/usr/bin/env python3
"""Fetch the hand-picked "cats" category.

A round whose AI image shows a cat needs three real paintings with a cat too,
otherwise the subject alone gives the answer away. The Met has only a handful of
public-domain paintings where the cat is more than a detail, so the works are listed
here by hand. Most are cropped (fractions of the full image: left, top, right, bottom)
so that the cat is clearly visible on a small tile; cropped works get "(detail)" in
their title.

    python3 scripts/fetch_cats.py
"""
from __future__ import annotations

import io
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fetch_human import LICENSE, MAX_SIDE, OBJECT, get  # noqa: E402

OUT = Path(__file__).resolve().parent.parent / "content" / "human"
CATEGORY = "cats"

# Met object ID -> crop, or None for the whole picture
WORKS: dict[int, tuple[float, float, float, float] | None] = {
    435852: (0.02, 0.03, 0.98, 0.97),   # Carracci, Two Children Teasing a Cat
    435887: (0.00, 0.30, 0.62, 0.98),   # Chardin, The Silver Tureen
    436545: (0.02, 0.47, 0.98, 0.95),   # Goya, Manuel Osorio Manrique de Zuñiga
    12940: (0.10, 0.28, 0.95, 0.86),    # Martha Bartlett with Kitten
    10210: (0.02, 0.36, 0.80, 0.97),    # Bradley, Emma Homan
    11040: (0.02, 0.50, 0.70, 0.98),    # Hathaway, Molly Wales Fobes
    436816: (0.42, 0.08, 0.99, 0.95),   # Keil, The Lacemaker
    438779: (0.05, 0.45, 0.95, 0.96),   # A Peasant Family
    10837: (0.28, 0.08, 0.80, 0.82),    # The Alling Children
    54626: (0.03, 0.03, 0.97, 0.97),    # Kyōsai, Cat Catching a Frog
    54747: (0.07, 0.10, 0.93, 0.92),    # Gyokushō, Cat Seen from Behind
    50826: (0.03, 0.25, 0.97, 0.97),    # Tōkō, Cat Watching a Spider
    36075: (0.08, 0.04, 0.92, 0.50),    # Zhu Ling, Black Cat and Narcissus
    51660: (0.14, 0.38, 0.92, 0.93),    # Hollyhocks and Cats
    752008: (0.10, 0.14, 0.92, 0.88),   # Shinkai, Dreaming Cat
}
# A crop smaller than this (of the picture's area) is labelled as a detail.
DETAIL_BELOW = 0.80


def main() -> int:
    catalog_path = OUT / "catalog.json"
    catalog: list[dict] = json.loads(catalog_path.read_text()) if catalog_path.exists() else []
    # A work lives in one category only: the bundled file name is its object ID.
    for e in catalog:
        if e["id"] in WORKS and e["category"] != CATEGORY:
            (OUT / e["file"]).unlink(missing_ok=True)
    catalog = [e for e in catalog if e["id"] not in WORKS]
    (OUT / CATEGORY).mkdir(parents=True, exist_ok=True)
    for oid, crop in WORKS.items():
        r = get(f"{OBJECT}/{oid}")
        r.raise_for_status()
        obj = r.json()
        if not obj.get("isPublicDomain") or not obj.get("primaryImage"):
            print(f"  ! {oid} is not public domain or has no image", file=sys.stderr)
            return 1
        r = get(obj["primaryImage"])
        r.raise_for_status()
        img = Image.open(io.BytesIO(r.content)).convert("RGB")
        title = obj.get("title") or "Untitled"
        if crop:
            w, h = img.size
            l, t, rt, b = crop
            img = img.crop((round(l * w), round(t * h), round(rt * w), round(b * h)))
            if (rt - l) * (b - t) < DETAIL_BELOW:
                title += " (detail)"
        img.thumbnail((MAX_SIDE, MAX_SIDE), Image.LANCZOS)
        rel = f"{CATEGORY}/{oid}.jpg"
        img.save(OUT / rel, "JPEG", quality=85, optimize=True)
        catalog.append({
            "id": oid,
            "category": CATEGORY,
            "file": rel,
            "title": title,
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
        print(f"  + {oid} {obj.get('artistDisplayName') or 'Unknown'}: {title} {img.size}")
    catalog.sort(key=lambda e: (e["category"], e["id"]))
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")
    print(f"catalog: {len(catalog)} images -> {catalog_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
