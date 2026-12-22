#!/usr/bin/env python3
"""Draw the stage map illustrations (frames, visitor, stairs, entrance, roof, room props).

Every picture is drawn here as ink-and-wash line art: each stroke is its own slightly
bowed line that overshoots its corners, and colour is laid in a little off-register,
the way a hand-inked and hand-coloured drawing looks. The drawings are written as SVG
and turned into PNGs for the asset catalog by render_map_art.js.

    python3 scripts/draw_map_art.py build/map-art        # writes *.svg + index.json
    node scripts/render_map_art.js build/map-art          # writes the image sets
"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

INK = "#1c1a17"
PAPER = "#fbf9f4"
VERMILION = "#c8361d"
GOLD = "#cfa144"
GOLD_DARK = "#a07a2a"
WOOD = "#8b5e3c"
WOOD_DARK = "#5f3d26"
STONE = "#ddd6c8"
STONE_DARK = "#bdb4a2"
GREEN = "#3d7a58"
GREEN_DARK = "#2a5a40"
SKY = "#b9cfd6"
CLOTH = "#ece6d8"
CLOTH_SHADE = "#d3cbb8"
BRASS = "#c9a24a"
GLOW = "#f3d98a"


class Sketch:
    def __init__(self, name: str, w: float, h: float, ink: str = INK):
        self.name, self.w, self.h, self.ink = name, w, h, ink
        self.r = random.Random(name.replace("-dark", ""))
        self.out: list[str] = []
        self.clips = 0

    # -- strokes ---------------------------------------------------------

    def _bow(self, p, q, wob):
        (x0, y0), (x1, y1) = p, q
        length = math.hypot(x1 - x0, y1 - y0) or 1
        nx, ny = -(y1 - y0) / length, (x1 - x0) / length
        k = min(wob, 0.2 + length * 0.018)
        a, b = self.r.uniform(-k, k), self.r.uniform(-k, k)
        return (f"C{x0 + (x1 - x0) * .33 + nx * a:.2f},{y0 + (y1 - y0) * .33 + ny * a:.2f} "
                f"{x0 + (x1 - x0) * .67 + nx * b:.2f},{y0 + (y1 - y0) * .67 + ny * b:.2f} {x1:.2f},{y1:.2f}")

    def line(self, p, q, w=1.3, color=None, over=0.9, wob=0.8, op=1.0):
        (x0, y0), (x1, y1) = p, q
        length = math.hypot(x1 - x0, y1 - y0) or 1
        ux, uy = (x1 - x0) / length, (y1 - y0) / length
        o0, o1 = self.r.uniform(0, over), self.r.uniform(0, over)
        j = lambda: self.r.uniform(-0.3, 0.3)  # noqa: E731
        a = (x0 - ux * o0 + j(), y0 - uy * o0 + j())
        b = (x1 + ux * o1 + j(), y1 + uy * o1 + j())
        self.out.append(f'<path d="M{a[0]:.2f},{a[1]:.2f}{self._bow(a, b, wob)}" fill="none" '
                        f'stroke="{color or self.ink}" stroke-width="{w}" stroke-linecap="round" opacity="{op}"/>')

    def wash(self, pts, fill, off=(0.9, 0.7), op=1.0):
        """Flat colour, laid slightly off the outline."""
        d = " ".join(f"{x + off[0] + self.r.uniform(-.4, .4):.2f},{y + off[1] + self.r.uniform(-.4, .4):.2f}"
                     for x, y in pts)
        self.out.append(f'<polygon points="{d}" fill="{fill}" opacity="{op}"/>')

    def poly(self, pts, fill=None, w=1.3, closed=True, off=(0.9, 0.7), stroke=True, color=None, fop=1.0):
        if fill:
            self.wash(pts, fill, off, fop)
        if stroke:
            pairs = list(zip(pts, pts[1:] + pts[:1])) if closed else list(zip(pts, pts[1:]))
            for p, q in pairs:
                self.line(p, q, w=w, color=color)

    def rect(self, x, y, width, height, **kw):
        self.poly([(x, y), (x + width, y), (x + width, y + height), (x, y + height)], **kw)

    def _smooth(self, pts, closed):
        n = len(pts)
        get = (lambda i: pts[i % n]) if closed else (lambda i: pts[max(0, min(n - 1, i))])
        d = f"M{pts[0][0]:.2f},{pts[0][1]:.2f}"
        for i in range(n if closed else n - 1):
            p0, p1, p2, p3 = get(i - 1), get(i), get(i + 1), get(i + 2)
            c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
            c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
            d += f"C{c1[0]:.2f},{c1[1]:.2f} {c2[0]:.2f},{c2[1]:.2f} {p2[0]:.2f},{p2[1]:.2f}"
        return d

    def blob(self, pts, fill=None, w=1.3, closed=True, off=(0.9, 0.7), stroke=True, color=None, jit=0.5, fop=1.0):
        """Smooth organic outline through the points."""
        jp = [(x + self.r.uniform(-jit, jit), y + self.r.uniform(-jit, jit)) for x, y in pts]
        if fill:
            fp = [(x + off[0], y + off[1]) for x, y in jp]
            self.out.append(f'<path d="{self._smooth(fp, True)}Z" fill="{fill}" opacity="{fop}"/>')
        if stroke:
            self.out.append(f'<path d="{self._smooth(jp, closed)}" fill="none" stroke="{color or self.ink}" '
                            f'stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>')

    def ellipse(self, cx, cy, rx, ry, n=10, start=0.0, **kw):
        pts = [(cx + rx * math.cos(start + 2 * math.pi * i / n) * (1 + self.r.uniform(-.03, .03)),
                cy + ry * math.sin(start + 2 * math.pi * i / n) * (1 + self.r.uniform(-.03, .03))) for i in range(n)]
        self.blob(pts, jit=0.0, **kw)

    def hatch(self, pts, spacing=3.0, angle=-45.0, w=0.7, op=0.45, color=None):
        """Shading lines clipped to a polygon."""
        self.clips += 1
        cid = f"{self.name}-c{self.clips}"
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        self.out.append(f'<clipPath id="{cid}"><polygon points="{" ".join(f"{x:.2f},{y:.2f}" for x, y in pts)}"/></clipPath>')
        self.out.append(f'<g clip-path="url(#{cid})">')
        t = math.tan(math.radians(angle))
        span = (y1 - y0) * abs(t) + (x1 - x0)
        x = x0 - (y1 - y0) * abs(t)
        while x < x0 + span:
            x += spacing * self.r.uniform(0.75, 1.25)
            self.line((x, y1), (x - (y1 - y0) * t, y0), w=w, op=op, color=color, over=0, wob=0.5)
        self.out.append("</g>")

    def dab(self, cx, cy, r, fill, op=1.0):
        self.ellipse(cx, cy, r, r * self.r.uniform(0.8, 1.1), n=7, fill=fill, stroke=False, off=(0, 0), fop=op)

    def svg(self) -> str:
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" '
                f'viewBox="0 0 {self.w} {self.h}">' + "".join(self.out) + "</svg>")


def arc(cx, cy, rx, ry, a0, a1, n):
    """Points along an ellipse from angle a0 to a1 (degrees, clockwise on screen)."""
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / (n - 1))),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / (n - 1)))) for i in range(n)]


# -- frames ------------------------------------------------------------------

FRAME = 84          # image size; the painting opening is OPENING points, centred
OPENING = 56


def frame(name: str, face: str, edge: str, ornate: bool, canvas: bool = False) -> Sketch:
    s = Sketch(name, FRAME, FRAME)
    o, i = 5.0, (FRAME - OPENING) / 2      # outer and inner inset
    a, b = FRAME - o, FRAME - i
    # cast shadow on the wall
    s.wash([(a, o + 4), (a + 3.5, o + 4), (a + 3.5, a + 4.5), (a, a + 4.5)], INK, off=(0, 0), op=0.18)
    s.wash([(o + 3, a), (a, a), (a, a + 4.5), (o + 3, a + 4.5)], INK, off=(0, 0), op=0.18)
    # moulding: four mitred boards
    top = [(o, o), (a, o), (b, i), (i, i)]
    right = [(a, o), (a, a), (b, b), (b, i)]
    bottom = [(a, a), (o, a), (i, b), (b, b)]
    left = [(o, a), (o, o), (i, i), (i, b)]
    for board, colour in ((top, face), (left, face), (right, edge), (bottom, edge)):
        s.wash(board, colour)
    s.hatch(bottom, spacing=2.6, angle=-50, op=0.35)
    s.hatch(right, spacing=2.6, angle=-50, op=0.35)
    if canvas:
        s.wash([(i, i), (b, i), (b, b), (i, b)], PAPER, off=(0, 0))
    s.rect(o, o, a - o, a - o, w=1.5)
    s.rect(i, i, OPENING, OPENING, w=1.2)
    for p, q in (((o, o), (i, i)), ((a, o), (b, i)), ((a, a), (b, b)), ((o, a), (i, b))):
        s.line(p, q, w=0.9, over=0)
    m = (o + i) / 2
    if ornate:
        # inner bead and a small leaf curl at each corner and mid-side
        s.rect(m + 1.5, m + 1.5, FRAME - 2 * m - 3, FRAME - 2 * m - 3, w=0.6, stroke=True)
        for cx, cy in ((m, m), (FRAME - m, m), (FRAME - m, FRAME - m), (m, FRAME - m)):
            s.ellipse(cx, cy, 2.6, 2.6, n=7, fill=GOLD_DARK, w=0.8)
        for cx, cy, horizontal in ((FRAME / 2, m, True), (FRAME / 2, FRAME - m, True),
                                   (m, FRAME / 2, False), (FRAME - m, FRAME / 2, False)):
            dx, dy = (5, 0) if horizontal else (0, 5)
            s.blob([(cx - dx, cy - dy), (cx - dx / 2 + dy / 3, cy - dy / 2 + dx / 3), (cx, cy),
                    (cx + dx / 2 - dy / 3, cy + dy / 2 - dx / 3), (cx + dx, cy + dy)], closed=False, w=0.8)
    else:
        # wood grain
        for k in range(3):
            y = o + 2.2 + k * 2.6
            s.line((o + 8 + k * 3, y), (a - 9 - k * 4, y + s.r.uniform(-.4, .4)), w=0.5, op=0.5, over=0)
        for k in range(2):
            x = o + 2.6 + k * 3
            s.line((x, o + 10 + k * 4), (x + s.r.uniform(-.4, .4), a - 10 - k * 3), w=0.5, op=0.5, over=0)
    return s


def veiled(name: str) -> Sketch:
    """A work not yet on show: dust sheet thrown over the frame."""
    s = Sketch(name, FRAME, FRAME)
    s.wash([(74, 14), (80, 14), (81, 80), (74, 80)], INK, off=(0, 0), op=0.12)
    s.wash([(12, 72), (74, 72), (74, 80), (12, 80)], INK, off=(0, 0), op=0.12)
    outline = [(9, 10), (20, 6.5), (42, 8), (64, 6.5), (75, 10), (77, 30), (76, 52), (78, 70),
               (71, 77), (63, 70), (55, 78), (46, 71), (38, 78), (29, 71), (21, 78), (13, 71), (6, 75),
               (7, 52), (8, 30)]
    s.blob(outline, fill=CLOTH, w=1.4, jit=0.4)
    # folds hanging from the top corners
    for x0, x1, y1 in ((16, 13, 70), (28, 29, 70), (42, 38, 76), (52, 55, 76), (66, 63, 69), (72, 73, 60)):
        s.blob([(x0, 12 + s.r.uniform(0, 4)), ((x0 + x1) / 2 + s.r.uniform(-1.5, 1.5), 40), (x1, y1)],
               closed=False, w=0.8, jit=0.3)
    s.hatch([(52, 14), (63, 12), (62, 68), (55, 75)], spacing=2.4, angle=-35, op=0.4)
    s.hatch([(13, 40), (21, 40), (21, 76), (13, 70)], spacing=2.4, angle=-35, op=0.4)
    s.wash([(29, 14), (40, 14), (38, 74), (30, 70)], CLOTH_SHADE, off=(0, 0), op=0.55)
    # cord tied round the middle with a tag
    s.blob([(8, 44), (25, 47), (42, 46), (60, 48), (77, 45)], closed=False, w=1.0, color=WOOD_DARK)
    s.poly([(44, 48), (53, 50), (51, 60), (42, 58)], fill=PAPER, w=0.9)
    s.line((46, 53), (50, 54), w=0.6, over=0)
    s.line((45.5, 56), (48.5, 56.6), w=0.6, over=0)
    return s


# -- people and architecture ---------------------------------------------------

def visitor(name: str) -> Sketch:
    """Museum-goer seen from behind, guide leaflet in hand."""
    s = Sketch(name, 40, 60)
    s.ellipse(20, 56, 13, 2.6, fill=INK, stroke=False, off=(0, 0), fop=0.18)
    # legs and shoes
    s.poly([(15, 40), (19.5, 40), (19, 53), (15.5, 53)], fill="#46536a", w=1.0)
    s.poly([(21, 40), (25.5, 40), (25, 53), (21.5, 53)], fill="#46536a", w=1.0)
    s.blob([(13, 54), (16, 52.5), (20, 54), (19, 56), (14, 56)], fill=WOOD_DARK, w=1.0)
    s.blob([(20.5, 54), (24, 52.5), (28, 54.5), (26, 56), (21, 56)], fill=WOOD_DARK, w=1.0)
    # coat
    s.blob([(13, 19), (20, 17), (27, 19), (30, 30), (31, 43), (25, 45), (20, 44), (14, 45), (9, 43), (10, 30)],
           fill=VERMILION, w=1.4, jit=0.4)
    s.line((20, 22), (20.4, 43), w=0.8)                      # back seam
    s.line((12, 36), (28, 36.4), w=0.8, over=0)              # belt
    s.hatch([(22, 22), (29, 24), (30, 42), (22, 43)], spacing=2.4, angle=-40, op=0.35)
    # arms: left hangs, right holds the leaflet out
    s.blob([(11, 21), (8, 30), (7.5, 39), (10.5, 39.5), (12, 31)], fill=VERMILION, w=1.1, jit=0.3)
    s.blob([(28, 21), (32, 27), (35, 32), (33, 34.5), (29, 30)], fill=VERMILION, w=1.1, jit=0.3)
    s.poly([(32, 27), (38.5, 25.5), (39, 33), (33, 34.5)], fill=PAPER, w=0.9)
    s.line((34, 29), (37.5, 28.3), w=0.5, over=0)
    s.line((34.3, 31.4), (37.6, 30.8), w=0.5, over=0)
    # scarf, head, beret
    s.blob([(14.5, 17.5), (20, 19.5), (25.5, 17.5), (25, 21), (20, 22.5), (15, 21)], fill=PAPER, w=1.0, jit=0.3)
    s.ellipse(20, 12, 6, 6.4, fill="#e8c9a8", w=1.2)
    s.blob([(13.5, 12), (14, 7), (20, 4.6), (26, 7), (26.5, 12), (23, 9.5), (17, 9.5)], fill=WOOD_DARK, w=1.1, jit=0.3)
    s.blob([(12, 7.5), (15, 3.5), (21, 2.2), (27, 4), (28.5, 7.5), (24, 8.6), (16, 8.8)], fill=INK, w=1.1, jit=0.3)
    s.line((20.5, 2.4), (21.5, 0.8), w=1.0, over=0)
    return s


def stairs(name: str, ink: str = INK) -> Sketch:
    """Flight of steps up to the next floor, with a handrail."""
    s = Sketch(name, 84, 78, ink)
    n, run, rise = 6, 10.0, 8.0
    x0, y0 = 8.0, 74.0
    profile = [(x0, y0)]
    for k in range(n):
        profile += [(x0 + k * run, y0 - (k + 1) * rise), (x0 + (k + 1) * run, y0 - (k + 1) * rise)]
    top = profile[-1]
    end = top[0] + 10
    s.wash(profile + [(end, top[1]), (end, y0)], STONE)
    for k in range(n):
        tread = (x0 + k * run, y0 - (k + 1) * rise)
        s.wash([tread, (tread[0] + run, tread[1]), (tread[0] + run, tread[1] + 2.4), (tread[0], tread[1] + 2.4)],
               PAPER, off=(0, 0), op=0.8)
    s.hatch([(x0 + run * 2.4, y0 - 1), (end - 1, top[1] + 8), (end - 1, y0 - 1)], spacing=2.8, angle=-45, op=0.4)
    s.poly(profile, closed=False, w=1.4)
    s.line(top, (end, top[1]), w=1.4)
    s.line((end, top[1]), (end, y0), w=1.4)
    s.line((x0 - 4, y0), (end + 2, y0), w=1.4)
    # balusters stand on the middle of each tread; the rail runs parallel to the flight
    rail = WOOD_DARK if ink == INK else ink
    foot = lambda k: (x0 + k * run + run / 2, y0 - (k + 1) * rise)  # noqa: E731
    for k in range(1, n - 1):
        bx, by = foot(k)
        s.line((bx, by), (bx + 0.3, by - 16), w=0.9, over=0.2)
    for k in (0, n - 1):                                    # newel posts
        bx, by = foot(k)
        s.rect(bx - 1.8, by - 19, 3.6, 19, fill=WOOD, w=1.0, off=(0.3, 0.3))
        s.ellipse(bx, by - 21.5, 2.6, 2.6, n=7, fill=BRASS, w=1.0)
    (ax, ay), (bx, by) = foot(0), foot(n - 1)
    s.line((ax, ay - 17), (bx, by - 17), w=2.4, color=rail, over=0.3)
    return s


def entrance(name: str) -> Sketch:
    """Front steps of the museum, seen from the street."""
    s = Sketch(name, 220, 96)
    cx = 110.0
    # doorway at the top of the steps: dark hall beyond, both leaves standing open
    s.wash([(cx - 17, 47)] + arc(cx, 8, 17, 18, 180, 360, 16) + [(cx + 17, 47)], "#3a332c", off=(0.5, 0.4))
    s.wash([(cx - 9, 47), (cx - 6, 20), (cx + 6, 20), (cx + 9, 47)], GLOW, off=(0, 0), op=0.55)
    for side in (-1, 1):
        leaf = [(cx + side * 17, 9), (cx + side * 27, 13), (cx + side * 27, 47), (cx + side * 17, 47)]
        s.poly(leaf, fill=WOOD, w=1.2)
        s.rect(cx + side * 22 - 3, 18, 6, 10, w=0.7, stroke=True)
        s.rect(cx + side * 22 - 3, 32, 6, 10, w=0.7, stroke=True)
        s.dab(cx + side * 19, 30, 1.0, BRASS)
    s.line((cx - 17, 47), (cx - 17, 8), w=1.5, over=0.2)
    s.line((cx + 17, 8), (cx + 17, 47), w=1.5, over=0.2)
    s.blob(arc(cx, 8, 17, 18, 180, 360, 7), closed=False, w=1.5, jit=0.3)
    s.blob(arc(cx, 8, 21, 22, 180, 360, 7), closed=False, w=1.0, jit=0.3)
    s.line((cx - 21, 8), (cx - 17, 8), w=1.0, over=0)
    s.line((cx + 17, 8), (cx + 21, 8), w=1.0, over=0)
    # steps narrowing towards the door
    widths, heights = [176, 152, 130, 110], [14, 12, 10, 9]
    y = 92.0
    for w, h in zip(widths, heights):
        riser = [(cx - w / 2, y - h), (cx + w / 2, y - h), (cx + w / 2, y), (cx - w / 2, y)]
        s.wash(riser, STONE)
        s.wash([(cx - w / 2, y - h), (cx + w / 2, y - h), (cx + w / 2, y - h + 3), (cx - w / 2, y - h + 3)],
               PAPER, off=(0, 0), op=0.85)
        s.hatch([(cx + w / 2 - 26, y - h + 3), (cx + w / 2, y - h + 3), (cx + w / 2, y), (cx + w / 2 - 34, y)],
                spacing=3, angle=-40, op=0.3)
        s.line((cx - w / 2, y - h), (cx + w / 2, y - h), w=1.3)
        s.line((cx - w / 2, y - h), (cx - w / 2, y), w=1.3)
        s.line((cx + w / 2, y - h), (cx + w / 2, y), w=1.3)
        y -= h
    s.line((cx - 92, 92), (cx + 92, 92), w=1.5)
    # carpet runner up the middle
    runner = [(cx - 15, 47), (cx + 15, 47), (cx + 21, 92), (cx - 21, 92)]
    s.wash(runner, VERMILION, off=(0, 0), op=0.9)
    s.line(runner[0], runner[3], w=1.0)
    s.line(runner[1], runner[2], w=1.0)
    yy = 92.0
    for h in heights[:-1]:
        yy -= h
        s.line((cx - 21 + (92 - yy) * 0.13, yy), (cx + 21 - (92 - yy) * 0.13, yy), w=0.7, over=0)
    # stone piers either side with clipped bay trees in tubs
    for side in (-1, 1):
        px = cx + side * 72
        s.rect(px - 12, 30, 24, 17, fill=STONE_DARK, w=1.3)
        s.rect(px - 14, 26, 28, 5, fill=STONE, w=1.2)
        s.hatch([(px + 2, 31), (px + 12, 31), (px + 12, 47), (px + 2, 47)], spacing=2.6, angle=-45, op=0.35)
        s.poly([(px - 7, 14), (px + 7, 14), (px + 5.5, 26), (px - 5.5, 26)], fill=WOOD, w=1.2)
        s.line((px - 6.3, 18), (px + 6.3, 18.3), w=0.7, over=0)
        s.line((px, 14), (px + 0.3, 5), w=1.4, color=WOOD_DARK)
        s.ellipse(px, -3 + 2, 10, 10.5, n=11, fill=GREEN, w=1.3)
        for _ in range(9):
            a, r = s.r.uniform(0, 6.28), s.r.uniform(1, 7)
            ex, ey = px + r * math.cos(a), -1 + r * math.sin(a)
            s.blob([(ex - 1.6, ey + .8), (ex, ey - 1), (ex + 1.6, ey + .6)], closed=False, w=0.7, jit=0.2)
        s.hatch([(px + 1, -6), (px + 10, -2), (px + 8, 8), (px + 1, 9)], spacing=2.3, angle=-40, op=0.35)
    return s


def entrance_fixed(name: str) -> Sketch:
    """Same drawing, shifted down so the trees are inside the canvas."""
    s = entrance(name)
    inner = "".join(s.out)
    s.out = [f'<g transform="translate(0,18)">{inner}</g>']
    s.h = 114
    return s


def roof(name: str) -> Sketch:
    """Top of the building: glazed lantern, balustrade and a flag."""
    s = Sketch(name, 240, 118)
    cx, base = 120.0, 112.0
    # balustrade along the parapet
    s.rect(8, base - 16, 224, 4, fill=STONE, w=1.2)
    s.rect(4, base - 4, 232, 6, fill=STONE_DARK, w=1.3, off=(0, 0))
    for k in range(21):
        x = 14 + k * 10.6
        if abs(x - cx) < 46:
            continue
        s.blob([(x - 1.2, base - 12), (x - 2.6, base - 9), (x - 1.2, base - 6), (x - 2.2, base - 4),
                (x + 2.2, base - 4), (x + 1.2, base - 6), (x + 2.6, base - 9), (x + 1.2, base - 12)],
               fill=STONE, w=0.9, jit=0.2)
    # drum of the lantern
    s.rect(cx - 44, base - 30, 88, 26, fill=STONE, w=1.4)
    s.rect(cx - 48, base - 34, 96, 5, fill=STONE_DARK, w=1.2)
    for k in range(5):
        x = cx - 34 + k * 17
        s.blob([(x - 4, base - 6), (x - 4, base - 20), (x, base - 25), (x + 4, base - 20), (x + 4, base - 6)],
               fill=SKY, w=1.0, jit=0.2)
        s.line((x, base - 24), (x, base - 6), w=0.6, over=0)
    s.hatch([(cx + 22, base - 29), (cx + 44, base - 29), (cx + 44, base - 5), (cx + 30, base - 5)],
            spacing=3, angle=-45, op=0.3)
    # glass dome with ribs
    s.wash(arc(cx, base - 34, 42, 48, 180, 360, 26), SKY, off=(0.8, 0.5))
    s.blob(arc(cx, base - 34, 42, 48, 180, 360, 9), closed=False, w=1.5, jit=0.3)
    for t in (-0.66, -0.33, 0, 0.33, 0.66):
        s.blob([(cx + t * 42, base - 34), (cx + t * 34, base - 60), (cx + t * 8, base - 81)],
               closed=False, w=0.8, jit=0.2)
    for yy, half in ((base - 48, 40), (base - 63, 33)):
        s.blob([(cx - half, yy), (cx, yy - 4), (cx + half, yy)], closed=False, w=0.7, jit=0.2)
    s.wash([(cx - 30, base - 58), (cx - 20, base - 70), (cx - 14, base - 66), (cx - 25, base - 52)],
           PAPER, off=(0, 0), op=0.7)
    # finial and flag
    s.ellipse(cx, base - 85, 3.4, 3.4, n=7, fill=BRASS, w=1.0)
    s.line((cx, base - 88), (cx + 0.4, base - 112), w=1.5)
    s.blob([(cx + 1, base - 111), (cx + 10, base - 113), (cx + 19, base - 108), (cx + 27, base - 110),
            (cx + 26, base - 99), (cx + 18, base - 97), (cx + 10, base - 101), (cx + 1, base - 99)],
           fill=VERMILION, w=1.2, jit=0.3)
    # two birds
    for bx, by in ((40, 28), (58, 18), (196, 34)):
        s.blob([(bx - 5, by - 2), (bx - 2, by - 3.5), (bx, by), (bx + 2.5, by - 3.8), (bx + 6, by - 2.5)],
               closed=False, w=1.0, jit=0.3)
    return s


# -- things on the wall ----------------------------------------------------------

def window(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 60, 84, ink)
    arch = [(8, 76)] + arc(30, 34, 22, 26.5, 180, 360, 9) + [(52, 76)]
    s.wash([(8, 76)] + arc(30, 34, 22, 26.5, 180, 360, 24) + [(52, 76)], SKY, off=(0.6, 0.4))
    # view: hills and a cypress
    s.wash([(8, 60), (14, 55), (20, 52), (26, 54), (32, 57), (38, 53), (44, 49), (52, 54), (52, 76), (8, 76)],
           "#9fbf9a", off=(0.6, 0.4))
    s.blob([(8, 60), (20, 52), (32, 57), (44, 49), (52, 54)], closed=False, w=0.8)
    s.blob([(40, 50), (41.5, 38), (43, 30), (44.5, 38), (46, 50)], fill=GREEN_DARK, w=0.8, jit=0.2)
    s.dab(20, 26, 4.5, PAPER, 0.9)
    s.dab(26, 28, 3.6, PAPER, 0.9)
    s.line((8, 76), (8, 34), w=1.6, over=0.3)
    s.line((52, 34), (52, 76), w=1.6, over=0.3)
    s.blob(arc(30, 34, 22, 26.5, 180, 360, 9), closed=False, w=1.6, jit=0.3)
    s.line((30, 8), (30.3, 76), w=1.2)
    s.line((8, 40), (52, 40.4), w=1.2)
    s.blob([(8, 34), (19, 28), (30, 40)], closed=False, w=0.8, jit=0.2)
    s.blob([(52, 34), (41, 28), (30, 40)], closed=False, w=0.8, jit=0.2)
    s.rect(4, 76, 52, 5, fill=STONE, w=1.3)
    s.hatch([(34, 77), (56, 77), (56, 81), (38, 81)], spacing=2.4, angle=-45, op=0.4)
    return s


def sconce(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 44, 70, ink)
    s.ellipse(22, 20, 17, 17, n=9, fill=GLOW, stroke=False, off=(0, 0), fop=0.35)
    s.ellipse(22, 20, 10, 10, n=9, fill=GLOW, stroke=False, off=(0, 0), fop=0.55)
    for a in range(-150, -20, 26):
        r0, r1 = 15, 20
        c, sn = math.cos(math.radians(a)), math.sin(math.radians(a))
        s.line((22 + r0 * c, 21 + r0 * sn), (22 + r1 * c, 21 + r1 * sn), w=0.8, over=0, color=BRASS)
    # shade
    s.poly([(15, 12), (29, 12), (33, 30), (11, 30)], fill=PAPER, w=1.3)
    s.hatch([(24, 13), (29, 13), (33, 30), (27, 30)], spacing=2.2, angle=-50, op=0.35)
    # arm and back plate
    s.blob([(22, 30), (22, 40), (18, 47), (22, 53), (28, 50)], closed=False, w=1.8, color=BRASS)
    s.blob([(22, 30), (22, 40), (18, 47), (22, 53), (28, 50)], closed=False, w=0.7)
    s.ellipse(29, 52, 5, 8, n=8, fill=BRASS, w=1.2)
    s.ellipse(29, 52, 1.4, 1.4, n=6, fill=ink, stroke=False, off=(0, 0))
    return s


def clock(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 46, 84, ink)
    s.poly([(12, 30), (34, 30), (32, 72), (23, 79), (14, 72)], fill=WOOD, w=1.3)
    s.hatch([(29, 36), (33.5, 36), (32, 71), (29, 73)], spacing=2.5, angle=-45, op=0.35)
    s.rect(18, 42, 10, 24, fill=WOOD_DARK, w=0.9)
    s.line((23, 42), (24.5, 60), w=0.9, over=0, color=BRASS)
    s.ellipse(24.7, 62, 3, 3, n=7, fill=BRASS, w=0.9)
    s.poly([(9, 8), (23, 2), (37, 8), (37, 12), (9, 12)], fill=WOOD_DARK, w=1.2)
    s.ellipse(23, 24, 14, 14, n=12, fill=WOOD, w=1.4)
    s.ellipse(23, 24, 10.5, 10.5, n=12, fill=PAPER, w=1.0)
    for k in range(12):
        a = math.radians(k * 30)
        s.line((23 + 8.2 * math.cos(a), 24 + 8.2 * math.sin(a)), (23 + 9.6 * math.cos(a), 24 + 9.6 * math.sin(a)),
               w=0.7, over=0, color=INK)
    s.line((23, 24), (23.4, 17.5), w=1.2, over=0, color=INK)
    s.line((23, 24), (28, 26.5), w=1.2, over=0, color=INK)
    return s


def shelf(s: Sketch, y: float, x0: float, x1: float) -> None:
    s.rect(x0, y, x1 - x0, 4, fill=WOOD, w=1.2)
    for bx in (x0 + 6, x1 - 10):
        s.blob([(bx, y + 4), (bx + 0.5, y + 10), (bx + 4, y + 4.5)], closed=False, w=1.0, jit=0.2)


def bust_shelf(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 52, 78, ink)
    shelf(s, 62, 4, 48)
    s.poly([(18, 54), (34, 54), (36, 62), (16, 62)], fill=STONE_DARK, w=1.2)
    # shoulders, neck, head in profile
    s.blob([(11, 54), (13, 44), (21, 40), (22, 34), (30, 34), (31, 40), (39, 44), (41, 54)], fill=STONE, w=1.3,
           jit=0.3)
    s.blob([(19, 20), (21, 12), (28, 9), (34, 13), (35, 20), (37, 24), (34.5, 26), (34, 31), (29, 35), (23, 34),
            (20, 28)], fill=STONE, w=1.3, jit=0.3)
    s.blob([(19, 20), (20, 11), (28, 7), (35, 12), (31, 13), (25, 14), (22, 19)], fill=STONE_DARK, w=1.0, jit=0.3)
    s.line((31.5, 21), (33, 21.3), w=0.8, over=0)
    s.line((31, 29), (33.4, 28.6), w=0.7, over=0)
    s.hatch([(13, 44), (21, 40), (22, 53), (12, 53)], spacing=2.3, angle=-45, op=0.4)
    s.hatch([(20, 15), (25, 14), (24, 33), (20, 28)], spacing=2.3, angle=-45, op=0.4)
    return s


def vase_shelf(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 52, 82, ink)
    shelf(s, 66, 4, 48)
    # stems and flowers first, vase in front
    for (fx, fy), colour in (((14, 16), VERMILION), ((26, 8), GLOW), ((38, 17), VERMILION), ((20, 26), PAPER),
                             ((33, 27), GLOW)):
        s.blob([(26, 44), ((26 + fx) / 2 + s.r.uniform(-2, 2), (44 + fy) / 2), (fx, fy)], closed=False, w=0.9,
               color=GREEN_DARK, jit=0.2)
        for k in range(5):
            a = math.radians(k * 72 + s.r.uniform(-10, 10))
            s.dab(fx + 3 * math.cos(a), fy + 3 * math.sin(a), 2.5, colour)
        s.ellipse(fx, fy, 3.6, 3.6, n=7, w=0.8)
        s.dab(fx, fy, 1.3, WOOD_DARK)
    for lx, ly, d in ((18, 34, -1), (34, 36, 1), (30, 20, 1)):
        s.blob([(lx, ly), (lx + d * 4, ly - 3.5), (lx + d * 8, ly - 1), (lx + d * 4, ly + 1.5)], fill=GREEN, w=0.8,
               jit=0.2)
    s.blob([(21, 42), (31, 42), (30, 47), (36, 54), (35, 62), (30, 66), (22, 66), (17, 62), (16, 54), (22, 47)],
           fill="#5d87a6", w=1.3, jit=0.3)
    s.blob([(17.5, 56), (22, 53), (26, 57), (30, 53), (34.5, 56)], closed=False, w=0.8, color=PAPER)
    s.hatch([(28, 48), (35, 54), (34, 62), (28, 65)], spacing=2.2, angle=-45, op=0.4)
    return s


# -- things on the floor ------------------------------------------------------------

def bench(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 74, 40, ink)
    s.ellipse(37, 36.5, 33, 2.2, fill=INK, stroke=False, off=(0, 0), fop=0.15)
    for x in (10, 58):
        s.poly([(x, 20), (x + 6, 20), (x + 5, 36), (x + 1, 36)], fill=WOOD_DARK, w=1.2)
    s.line((14, 29), (60, 29.4), w=1.1)
    s.blob([(5, 12), (20, 9.5), (37, 9), (54, 9.5), (69, 12), (70, 19), (54, 21), (37, 21.5), (20, 21), (4, 19)],
           fill="#8c3b2e", w=1.4, jit=0.3)
    for x in (16, 27, 37, 47, 58):
        s.dab(x, 15, 1.1, ink)
        s.blob([(x - 4, 12), (x, 15), (x + 4, 12)], closed=False, w=0.5, jit=0.2)
    s.hatch([(40, 10), (69, 12), (70, 19), (44, 21)], spacing=2.6, angle=-45, op=0.35)
    return s


def palm(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 54, 72, ink)
    s.ellipse(27, 68.5, 17, 2.2, fill=INK, stroke=False, off=(0, 0), fop=0.15)
    for tip, bend in (((6, 16), (16, 24)), ((16, 5), (22, 18)), ((30, 2), (28, 18)), ((44, 8), (34, 20)),
                      ((51, 22), (38, 26)), ((4, 32), (16, 32)), ((49, 36), (38, 36))):
        base = (27, 46)
        dx, dy = tip[0] - bend[0], tip[1] - bend[1]
        n = math.hypot(dx, dy) or 1
        px, py = -dy / n * 3.4, dx / n * 3.4
        s.blob([base, (bend[0] + px, bend[1] + py), tip, (bend[0] - px, bend[1] - py)], fill=GREEN, w=1.0, jit=0.3)
        s.blob([base, bend, tip], closed=False, w=0.6, jit=0.2)
    s.poly([(17, 46), (37, 46), (34, 66), (20, 66)], fill="#b8663e", w=1.3)
    s.rect(15, 43, 24, 5, fill="#c97a4e", w=1.2)
    s.hatch([(28, 48), (37, 48), (34, 66), (28, 66)], spacing=2.4, angle=-45, op=0.4)
    return s


def plinth(name: str, ink: str = INK) -> Sketch:
    """Bronze horse, one foreleg raised, on a stone plinth."""
    s = Sketch(name, 58, 82, ink)
    bronze, deep = "#7c8a66", "#56634a"
    s.ellipse(29, 78.5, 21, 2.4, fill=INK, stroke=False, off=(0, 0), fop=0.15)
    # plinth
    s.rect(14, 47, 30, 27, fill=STONE, w=1.3)
    s.rect(10, 42, 38, 5, fill=STONE_DARK, w=1.2)
    s.rect(10, 73, 38, 4.5, fill=STONE_DARK, w=1.2)
    s.hatch([(31, 48), (44, 48), (44, 73), (31, 73)], spacing=2.6, angle=-45, op=0.35)
    s.rect(19, 54, 14, 8, fill=PAPER, w=0.7)
    s.line((21, 57), (31, 57.3), w=0.5, over=0)
    s.line((21, 59.6), (28, 59.8), w=0.5, over=0)
    # bronze base
    s.rect(11, 38.5, 35, 3.5, fill=deep, w=1.1)
    # far-side legs, darker
    s.blob([(20.5, 24.5), (23.8, 25.5), (22.8, 30.5), (24.2, 34), (23.8, 38), (21.6, 38), (21.8, 34.5), (20.4, 31)],
           fill=deep, w=1.0, jit=0.2)
    s.blob([(37.5, 22), (40, 22), (43.6, 26.2), (42.2, 29.4), (42.6, 32.6), (40.6, 32.8), (40.2, 29.2), (41, 27),
            (37.6, 25.2)], fill=deep, w=1.0, jit=0.2)
    # tail, falling clear of the hocks
    s.blob([(16.4, 16.6), (12.4, 17.6), (9.6, 22), (9, 28), (10.2, 33), (12, 31), (12, 26), (13.4, 22), (16, 20)],
           fill=deep, w=1.1, jit=0.25)
    s.blob([(13.6, 19.4), (11.4, 24), (10.8, 30)], closed=False, w=0.6, jit=0.2)
    # barrel: croup, belly, chest
    s.blob([(34, 15.2), (28, 16.6), (21, 15), (16.6, 17.4), (15.4, 22.6), (19.6, 26), (28, 27.2), (35.6, 25.8),
            (39.4, 21.6), (38.8, 17.4)], fill=bronze, w=1.3, jit=0.25)
    # near-side legs: hind leg bends back at the hock, foreleg stands straight
    s.blob([(16.2, 22), (21.4, 24.4), (19.6, 29.6), (19.2, 31.4), (20.2, 35), (20, 38), (17.6, 38), (17.6, 35),
            (16.2, 31), (16.6, 28.4), (15.4, 25.6)], fill=bronze, w=1.1, jit=0.2)
    s.blob([(34.4, 24.4), (37.8, 24.6), (37.2, 30.6), (37.4, 34.4), (37.6, 38), (35.2, 38), (35.4, 34.4),
            (34.8, 30.6)], fill=bronze, w=1.1, jit=0.2)
    for hx in (18.8, 36.4, 22.7):
        s.wash([(hx - 1.5, 36.4), (hx + 1.5, 36.4), (hx + 1.7, 38.2), (hx - 1.7, 38.2)], INK, off=(0, 0), op=0.55)
    s.wash([(40.4, 31.2), (42.8, 31), (43, 33), (40.4, 33.2)], INK, off=(0, 0), op=0.55)
    # arched neck and head
    s.blob([(33.6, 15.8), (36.4, 9.6), (40, 5), (42.2, 4.2), (44.4, 6.2), (46.4, 9.4), (49.6, 13.2), (49.2, 15.2),
            (47, 15.6), (44.6, 13.2), (43, 12.8), (41.8, 16.4), (39.6, 20.6), (36, 19.6)],
           fill=bronze, w=1.3, jit=0.2)
    s.blob([(41.4, 4.8), (42.2, 1.4), (43.6, 4.6)], fill=bronze, w=1.0, jit=0.15)       # ear
    s.dab(45.2, 9, 0.8, INK)                                                              # eye
    s.line((48.4, 13.6), (48.8, 14), w=0.9, over=0)                                       # nostril
    s.blob([(46.6, 15.2), (47.8, 14.6), (49, 14.8)], closed=False, w=0.6, jit=0.1)       # mouth
    # mane down the crest
    for (x, y), (dx, dy) in (((40.2, 4.6), (-2.6, 2.2)), ((38.6, 6.6), (-2.8, 2.4)), ((37.2, 8.8), (-2.8, 2.6)),
                             ((36, 11), (-2.6, 2.8)), ((34.8, 13.4), (-2.2, 2.6))):
        s.blob([(x, y), (x + dx * 0.6, y + dy * 0.3), (x + dx, y + dy)], closed=False, w=1.0, jit=0.2)
    # modelling: shadow under the belly and on the quarters, light along the back
    s.hatch([(17, 21.5), (38.5, 21.5), (36, 26), (28, 27.2), (19.6, 26)], spacing=2.2, angle=-50, op=0.4)
    s.blob([(22, 17.2), (27, 18.2), (32, 17.4)], closed=False, w=0.8, color=PAPER, jit=0.2)
    s.blob([(38.8, 9), (37.6, 12)], closed=False, w=0.8, color=PAPER, jit=0.2)
    return s


def stanchions(name: str, ink: str = INK) -> Sketch:
    s = Sketch(name, 78, 46, ink)
    for x in (12, 66):
        s.ellipse(x, 42.5, 9, 2, fill=INK, stroke=False, off=(0, 0), fop=0.15)
        s.ellipse(x, 40, 7, 2.6, n=8, fill=BRASS, w=1.1)
        s.line((x, 39), (x + 0.3, 10), w=2.4, over=0, color=BRASS)
        s.line((x - 1.4, 39), (x - 1.1, 10), w=0.7, over=0)
        s.line((x + 1.5, 39), (x + 1.8, 10), w=0.7, over=0)
        s.ellipse(x + 0.3, 7, 3.4, 3.4, n=7, fill=BRASS, w=1.1)
    s.blob([(13, 13), (26, 23), (39, 26), (52, 23), (65, 13)], closed=False, w=3.4, color=VERMILION, jit=0.3)
    s.blob([(13, 11.5), (26, 21.5), (39, 24.5), (52, 21.5), (65, 11.5)], closed=False, w=0.7, jit=0.3)
    s.blob([(13, 14.6), (26, 24.6), (39, 27.6), (52, 24.6), (65, 14.6)], closed=False, w=0.7, jit=0.3)
    return s


def drawings() -> list[Sketch]:
    out = [
        frame("MapFrameGilt", GOLD, GOLD_DARK, ornate=True),
        frame("MapFrameWood", WOOD, WOOD_DARK, ornate=False),
        frame("MapFrameEbony", "#4a443c", "#2b2722", ornate=True),
        frame("MapFrameNext", GOLD, GOLD_DARK, ornate=True, canvas=True),
        veiled("MapFrameVeiled"),
        visitor("MapVisitor"),
        entrance_fixed("MapEntrance"),
        roof("MapRoof"),
    ]
    for make, label in ((stairs, "MapStairs"), (window, "MapWindow"), (sconce, "MapSconce"), (clock, "MapClock"),
                        (bust_shelf, "MapBust"), (vase_shelf, "MapVase"), (bench, "MapBench"), (palm, "MapPalm"),
                        (plinth, "MapPlinth"), (stanchions, "MapStanchions")):
        out.append(make(label))
        out.append(make(label + "Dark", PAPER))     # light line work for the dark gallery
    return out


def main() -> int:
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "build/map-art")
    out.mkdir(parents=True, exist_ok=True)
    index = []
    for s in drawings():
        (out / f"{s.name}.svg").write_text(s.svg())
        index.append({"name": s.name, "width": s.w, "height": s.h})
    (out / "index.json").write_text(json.dumps(index, indent=1) + "\n")
    print(f"{len(index)} drawings -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
