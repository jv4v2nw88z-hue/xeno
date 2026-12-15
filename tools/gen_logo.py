#!/usr/bin/env python3
"""Builds the XENO logo (assets/ui/logo.svg) and the app icon (assets/ui/icon.svg) from the Xeno
Sensor glyph strokes (tools/gen_font.py), widened and cut by thin horizontal scan gaps so the letters
read like a lidar scan. White on transparent: the game tints it (TitleScreen, shaders/ui_logo_scan).
Own work, CC0. Usage: python3 tools/gen_logo.py   (needs shapely)
"""
from pathlib import Path

from shapely.affinity import translate
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.ops import unary_union

import gen_font

OUT = Path(__file__).resolve().parent.parent / "assets" / "ui"
WORD = "XENO"
UNIT_X = 46.0       # px per glyph grid unit across (wider than the font: a display face)
UNIT_Y = 38.0       # px per grid unit up
STROKE = 30.0
LETTER_GAP = 70.0
SCAN_STEP = 19.0    # a scan gap every SCAN_STEP px
SCAN_GAP = 3.0
MARGIN = 40.0


def letter(ch: str):
    shapes = []
    for stroke in gen_font.GLYPHS[ch]:
        pts = [(x * UNIT_X, (6 - y) * UNIT_Y) for x, y in stroke]   # SVG: y down
        if len(pts) == 1:
            shapes.append(Point(pts[0]).buffer(STROKE * 0.5, cap_style=3))
        else:
            shapes.append(LineString(pts).buffer(STROKE * 0.5, cap_style=3, join_style=2, mitre_limit=1.6))
    return unary_union(shapes)


def path_d(shape) -> str:
    polys = [shape] if isinstance(shape, Polygon) else list(getattr(shape, "geoms", []))
    out = []
    for poly in polys:
        if not isinstance(poly, Polygon):
            continue
        for ring in [poly.exterior, *poly.interiors]:
            pts = list(ring.coords)[:-1]
            out.append("M" + " L".join("%.1f %.1f" % p for p in pts) + " Z")
    return " ".join(out)


def scan_cut(shape, top: float, bottom: float):
    gaps = []
    y = top + SCAN_STEP
    while y < bottom:
        gaps.append(box(-1e4, y, 1e4, y + SCAN_GAP))
        y += SCAN_STEP
    return shape.difference(unary_union(gaps))


def build_logo() -> None:
    parts = []
    x = 0.0
    for ch in WORD:
        parts.append(translate(letter(ch), x, 0.0))
        x += 4 * UNIT_X + LETTER_GAP
    word = unary_union(parts)
    minx, miny, maxx, maxy = word.bounds
    word = translate(word, MARGIN - minx, MARGIN - miny)
    h = maxy - miny
    word = scan_cut(word, MARGIN, MARGIN + h)
    w = maxx - minx + MARGIN * 2
    total_h = h + MARGIN * 2
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">\n'
           '<path fill="#ffffff" fill-rule="evenodd" d="%s"/>\n</svg>\n') % (w, total_h, w, total_h, path_d(word))
    (OUT / "logo.svg").write_text(svg)
    print("wrote", OUT / "logo.svg", int(w), int(total_h))


def build_icon() -> None:
    size = 256.0
    ch = letter("X")
    minx, miny, maxx, maxy = ch.bounds
    scale_pad = 44.0
    ch = translate(ch, (size - (maxx - minx)) * 0.5 - minx, (size - (maxy - miny)) * 0.5 - miny)
    ch = scan_cut(ch, 0.0, size)
    frame = box(8, 8, size - 8, size - 8).difference(box(18, 18, size - 18, size - 18))
    corners = unary_union([frame.difference(box(scale_pad + 8, 0, size - scale_pad - 8, size)),
                           frame.difference(box(0, scale_pad + 8, size, size - scale_pad - 8))])
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">\n'
           '<rect width="256" height="256" fill="#020a05"/>\n'
           '<path fill="#7dffa0" fill-rule="evenodd" d="%s"/>\n'
           '<path fill="#ffb021" d="%s"/>\n</svg>\n') % (path_d(ch), path_d(corners))
    (OUT / "icon.svg").write_text(svg)
    print("wrote", OUT / "icon.svg")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    build_logo()
    build_icon()
