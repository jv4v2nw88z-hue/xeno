#!/usr/bin/env python3
"""Builds the Xeno Sensor fonts (assets/fonts/xeno_sensor_*.ttf): our own monospaced, chamfered
stroke font for the HUD and menus. Every glyph is a polyline on a 4 x 6 grid (y up, cap height 6),
stroked to an outline with shapely and written with fontTools. Lowercase letters are small capitals
(the uppercase strokes, scaled down). Own work, CC0 (docs/asset-licences.md).

Usage: python3 tools/gen_font.py            (needs: pip install fonttools shapely)
Re-run after changing a glyph; commit the .ttf files it writes.
"""
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.geometry import LineString, MultiPolygon, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "fonts"
FAMILY = "Xeno Sensor"
UPM = 1000
ADVANCE = 620
GRID_X = 110.0          # font units per grid unit across
GRID_Y = 116.0          # font units per grid unit up (cap height 6 units = 696)
LEFT = 90.0             # x of grid column 0
ASCENT = 900
DESCENT = 260
SMALL_CAP_Y = 0.76      # lowercase height as a share of the capitals
SMALL_CAP_X = 0.9
WEIGHTS = {"Regular": 90.0, "Bold": 118.0}
# Xeno Block: the same strokes on a narrow, tall grid with a heavy pen, a bold condensed face for
# titles, headers and buttons (docs/art-direction.md: "bold condensed UI sans").
BLOCK = {"style": "Block", "weight": 156.0, "grid_x": 82.0, "grid_y": 130.0, "left": 84.0, "advance": 580}

# Each glyph: a list of strokes; a stroke is a list of (x, y) grid points. One point is a dot.
O_RING = [(1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5), (4, 1), (3, 0), (1, 0)]
S_PATH = [(4, 5), (3, 6), (1, 6), (0, 5), (0, 4), (1, 3), (3, 3), (4, 2), (4, 1), (3, 0), (1, 0), (0, 1)]
GLYPHS = {
    "A": [[(0, 0), (0, 5), (1, 6), (3, 6), (4, 5), (4, 0)], [(0, 3), (4, 3)]],
    "B": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)], [(3, 3), (4, 2), (4, 1), (3, 0), (0, 0)]],
    "C": [[(4, 6), (1, 6), (0, 5), (0, 1), (1, 0), (4, 0)]],
    "D": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 1), (3, 0), (0, 0)]],
    "E": [[(4, 6), (0, 6), (0, 0), (4, 0)], [(0, 3), (3, 3)]],
    "F": [[(4, 6), (0, 6), (0, 0)], [(0, 3), (3, 3)]],
    "G": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (3, 0), (4, 1), (4, 3), (2, 3)]],
    "H": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 3), (4, 3)]],
    "I": [[(1, 6), (3, 6)], [(2, 6), (2, 0)], [(1, 0), (3, 0)]],
    "J": [[(2, 6), (4, 6), (4, 1), (3, 0), (1, 0), (0, 1)]],
    "K": [[(0, 0), (0, 6)], [(0, 3), (1, 3), (4, 6)], [(1, 3), (4, 0)]],
    "L": [[(0, 6), (0, 0), (4, 0)]],
    "M": [[(0, 0), (0, 6), (2, 3.5), (4, 6), (4, 0)]],
    "N": [[(0, 0), (0, 6), (4, 0), (4, 6)]],
    "O": [O_RING],
    "P": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)]],
    "Q": [O_RING, [(2.4, 1.6), (4, 0)]],
    "R": [[(0, 0), (0, 6), (3, 6), (4, 5), (4, 4), (3, 3), (0, 3)], [(2, 3), (4, 0)]],
    "S": [S_PATH],
    "T": [[(0, 6), (4, 6)], [(2, 6), (2, 0)]],
    "U": [[(0, 6), (0, 1), (1, 0), (3, 0), (4, 1), (4, 6)]],
    "V": [[(0, 6), (0, 2), (2, 0), (4, 2), (4, 6)]],
    "W": [[(0, 6), (0, 0), (2, 2), (4, 0), (4, 6)]],
    "X": [[(0, 6), (0, 5), (4, 1), (4, 0)], [(0, 0), (0, 1), (4, 5), (4, 6)]],
    "Y": [[(0, 6), (0, 5), (2, 3), (4, 5), (4, 6)], [(2, 3), (2, 0)]],
    "Z": [[(0, 6), (4, 6), (4, 5), (0, 1), (0, 0), (4, 0)]],
    "0": [O_RING, [(1.2, 1.6), (2.8, 4.4)]],
    "1": [[(0.8, 4.8), (2, 6), (2, 0)], [(0.8, 0), (3.2, 0)]],
    "2": [[(0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (0, 1), (0, 0), (4, 0)]],
    "3": [[(0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (3, 3), (1.4, 3)], [(3, 3), (4, 2), (4, 1), (3, 0), (1, 0), (0, 1)]],
    "4": [[(3, 0), (3, 6), (0, 2.2), (0, 2), (4, 2)]],
    "5": [[(4, 6), (0, 6), (0, 3.2), (3, 3.2), (4, 2.2), (4, 1), (3, 0), (0, 0)]],
    "6": [[(4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)]],
    "7": [[(0, 6), (4, 6), (4, 5), (1.6, 0)]],
    "8": [[(1, 3), (0, 4), (0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (3, 3), (1, 3), (0, 2), (0, 1), (1, 0),
           (3, 0), (4, 1), (4, 2), (3, 3)]],
    "9": [[(0, 1), (1, 0), (3, 0), (4, 1), (4, 5), (3, 6), (1, 6), (0, 5), (0, 4), (1, 3), (4, 3)]],
    ".": [[(2, 0)]],
    ",": [[(2, 0.2), (1.4, -1.0)]],
    ":": [[(2, 0)], [(2, 3.6)]],
    ";": [[(2, 3.6)], [(2, 0.2), (1.4, -1.0)]],
    "!": [[(2, 6), (2, 2)], [(2, 0)]],
    "?": [[(0, 5), (1, 6), (3, 6), (4, 5), (4, 4), (2, 2.6), (2, 1.8)], [(2, 0)]],
    "'": [[(2, 6.2), (2, 4.8)]],
    '"': [[(1.3, 6.2), (1.3, 4.8)], [(2.7, 6.2), (2.7, 4.8)]],
    "`": [[(1.5, 6.4), (2.3, 5.6)]],
    "-": [[(0.6, 3), (3.4, 3)]],
    "+": [[(0.4, 3), (3.6, 3)], [(2, 1.4), (2, 4.6)]],
    "=": [[(0.4, 2), (3.6, 2)], [(0.4, 4), (3.6, 4)]],
    "_": [[(0, -0.8), (4, -0.8)]],
    "/": [[(0.4, -0.4), (3.6, 6.4)]],
    "\\": [[(0.4, 6.4), (3.6, -0.4)]],
    "|": [[(2, -1.2), (2, 7)]],
    "(": [[(3, 7), (1.8, 5.8), (1.8, 0.2), (3, -1)]],
    ")": [[(1, 7), (2.2, 5.8), (2.2, 0.2), (1, -1)]],
    "[": [[(3, 7), (1.6, 7), (1.6, -1), (3, -1)]],
    "]": [[(1, 7), (2.4, 7), (2.4, -1), (1, -1)]],
    "{": [[(3, 7), (2.2, 7), (1.8, 6.6), (1.8, 3.6), (1, 3), (1.8, 2.4), (1.8, -0.6), (2.2, -1), (3, -1)]],
    "}": [[(1, 7), (1.8, 7), (2.2, 6.6), (2.2, 3.6), (3, 3), (2.2, 2.4), (2.2, -0.6), (1.8, -1), (1, -1)]],
    "<": [[(3.6, 5.2), (0.4, 3), (3.6, 0.8)]],
    ">": [[(0.4, 5.2), (3.6, 3), (0.4, 0.8)]],
    "%": [[(0.4, 0), (3.6, 6)], [(0, 6), (1.2, 6), (1.2, 4.6), (0, 4.6), (0, 6)], [(2.8, 1.4), (4, 1.4), (4, 0), (2.8, 0), (2.8, 1.4)]],
    "#": [[(1.3, 0.4), (1.3, 5.6)], [(2.7, 0.4), (2.7, 5.6)], [(0, 2), (4, 2)], [(0, 4), (4, 4)]],
    "*": [[(2, 4.6), (2, 1.4)], [(0.6, 3.8), (3.4, 2.2)], [(0.6, 2.2), (3.4, 3.8)]],
    "&": [[(4, 0), (0.8, 4.2), (0.8, 5.2), (1.6, 6), (2.4, 6), (3.2, 5.2), (3.2, 4.4), (0, 2), (0, 1),
           (1, 0), (2.6, 0), (4, 2)]],
    "@": [[(3, 2), (3, 4), (1.6, 4), (1.6, 2), (4, 2), (4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0), (4, 0)]],
    "$": [S_PATH, [(2, 6.8), (2, -0.8)]],
    "^": [[(0.8, 4.6), (2, 6), (3.2, 4.6)]],
    "~": [[(0.3, 2.8), (1.2, 3.6), (2.8, 2.4), (3.7, 3.2)]],
    "°": [[(1.4, 6), (2.6, 6), (2.6, 4.8), (1.4, 4.8), (1.4, 6)]],          # degree
    "·": [[(2, 3)]],                                                         # middle dot
    "×": [[(1, 1.8), (3, 4.2)], [(1, 4.2), (3, 1.8)]],                        # multiply
    "–": [[(0.2, 3), (3.8, 3)]],                                             # en dash
    "—": [[(-0.6, 3), (4.6, 3)]],                                            # em dash
    "…": [[(0.4, 0)], [(2, 0)], [(3.6, 0)]],                                 # ellipsis
    "←": [[(4, 3), (0, 3)], [(1.6, 4.6), (0, 3), (1.6, 1.4)]],               # arrows
    "→": [[(0, 3), (4, 3)], [(2.4, 4.6), (4, 3), (2.4, 1.4)]],
    "↑": [[(2, 0), (2, 6)], [(0.4, 4.4), (2, 6), (3.6, 4.4)]],
    "↓": [[(2, 6), (2, 0)], [(0.4, 1.6), (2, 0), (3.6, 1.6)]],
    "▲": "fill:" ,  # placeholders replaced below
}
FILLED = {
    "▲": [(0, 0.5), (4, 0.5), (2, 5.5)],                                     # up triangle
    "▼": [(0, 5.5), (4, 5.5), (2, 0.5)],                                     # down triangle
    "◆": [(2, 0.5), (4, 3), (2, 5.5), (0, 3)],                               # diamond
    "■": [(0.4, 1), (3.6, 1), (3.6, 5), (0.4, 5)],                           # square
}
del GLYPHS["▲"]


# The grid that to_units maps onto; build() swaps it for the Block face.
_grid = {"x": GRID_X, "y": GRID_Y, "left": LEFT}


def to_units(x: float, y: float) -> tuple[float, float]:
    return _grid["left"] + x * _grid["x"], y * _grid["y"]


def stroke_outline(strokes: list, half: float, sx: float = 1.0, sy: float = 1.0, ox: float = 0.0):
    shapes = []
    for stroke in strokes:
        pts = [to_units(ox + x * sx, y * sy) for x, y in stroke]
        if len(pts) == 1:
            shapes.append(Point(pts[0]).buffer(half, cap_style=3))
        else:
            # Square caps and mitred joins keep the chamfered, machined look.
            shapes.append(LineString(pts).buffer(half, cap_style=3, join_style=2, mitre_limit=1.6))
    return unary_union(shapes)


def polygons_of(shape) -> list:
    if shape.is_empty:
        return []
    if isinstance(shape, Polygon):
        return [shape]
    if isinstance(shape, MultiPolygon):
        return list(shape.geoms)
    return [g for g in getattr(shape, "geoms", []) if isinstance(g, Polygon)]


def draw(shape, pen) -> None:
    # TrueType: outer contours clockwise, holes counter-clockwise (orient(..., -1)).
    for poly in polygons_of(shape):
        poly = orient(poly.simplify(0.5), sign=-1.0)
        for ring in [poly.exterior, *poly.interiors]:
            pts = [(round(x), round(y)) for x, y in list(ring.coords)[:-1]]
            clean = [p for i, p in enumerate(pts) if p != pts[i - 1]]
            if len(clean) < 3:
                continue
            pen.moveTo(clean[0])
            for p in clean[1:]:
                pen.lineTo(p)
            pen.closePath()


def glyph_name(ch: str) -> str:
    if ch.isalnum() and ch.isascii():
        return ch if ch.isupper() or ch.isdigit() else ch + ".sc"
    return "uni%04X" % ord(ch)


def build(style: str, weight: float, grid_x: float = GRID_X, grid_y: float = GRID_Y,
          left: float = LEFT, advance: int = ADVANCE) -> Path:
    _grid.update({"x": grid_x, "y": grid_y, "left": left})
    half = weight * 0.5
    order = [".notdef", "space"]
    glyphs: dict = {}
    cmap: dict = {32: "space"}
    pen = TTGlyphPen(None)
    glyphs["space"] = pen.glyph()
    # .notdef: an outlined box.
    pen = TTGlyphPen(None)
    draw(stroke_outline([[(0, 0), (4, 0), (4, 6), (0, 6), (0, 0)]], half), pen)
    glyphs[".notdef"] = pen.glyph()
    for ch, strokes in GLYPHS.items():
        pen = TTGlyphPen(None)
        draw(stroke_outline(strokes, half), pen)
        name = glyph_name(ch)
        glyphs[name] = pen.glyph()
        order.append(name)
        cmap[ord(ch)] = name
        if ch.isascii() and ch.isalpha():
            # Lowercase: the same strokes as small capitals, centred in the cell.
            pen = TTGlyphPen(None)
            ox = 4.0 * (1.0 - SMALL_CAP_X) * 0.5
            draw(stroke_outline(strokes, half, SMALL_CAP_X, SMALL_CAP_Y, ox), pen)
            low = ch.lower() + ".sc"
            glyphs[low] = pen.glyph()
            order.append(low)
            cmap[ord(ch.lower())] = low
    for ch, pts in FILLED.items():
        pen = TTGlyphPen(None)
        draw(Polygon([to_units(x, y) for x, y in pts]), pen)
        name = glyph_name(ch)
        glyphs[name] = pen.glyph()
        order.append(name)
        cmap[ord(ch)] = name

    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    metrics = {}
    glyf = fb.font["glyf"]
    for name in order:
        g = glyf[name]
        lsb = g.xMin if hasattr(g, "xMin") and g.numberOfContours else 0
        metrics[name] = (advance, lsb)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=ASCENT, descent=-DESCENT)
    fb.setupNameTable({
        "familyName": FAMILY,
        "styleName": style,
        "uniqueFontIdentifier": "XenoSensor-%s" % style,
        "fullName": "%s %s" % (FAMILY, style),
        "psName": "XenoSensor-%s" % style,
        "version": "Version 1.000",
        "copyright": "Made for Xeno. CC0 1.0: no rights reserved.",
        "licenseDescription": "CC0 1.0 Universal (public domain dedication)",
    })
    fb.setupOS2(sTypoAscender=ASCENT, sTypoDescender=-DESCENT, sTypoLineGap=0, usWinAscent=ASCENT,
                usWinDescent=DESCENT, sCapHeight=round(6 * grid_y), sxHeight=round(6 * grid_y * SMALL_CAP_Y),
                usWeightClass={"Bold": 700, "Block": 900}.get(style, 400), fsType=0,
                fsSelection=0x40 if style == "Regular" else 0x20)
    fb.setupPost(isFixedPitch=1)
    fb.font["head"].macStyle = 0 if style == "Regular" else 1
    path = OUT_DIR / ("xeno_sensor_%s.ttf" % style.lower())
    fb.save(str(path))
    return path


if __name__ == "__main__":
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for style, weight in WEIGHTS.items():
        print("wrote", build(style, weight))
    print("wrote", build(BLOCK["style"], BLOCK["weight"], BLOCK["grid_x"], BLOCK["grid_y"], BLOCK["left"],
                         BLOCK["advance"]))
