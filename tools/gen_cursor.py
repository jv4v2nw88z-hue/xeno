#!/usr/bin/env python3
"""Builds the in-run crosshair cursor after Brian's
reference (docs/references/cursor-reference.jpg, 2026-12-17): a rusty hazard-yellow outer ring of
three big bolted plates with thin ring arcs between them, a bolted steel inner ring, and a yellow
crosshair circle with four ticks and a centre dot.

Three layers per size, so the game can spin them (Brian, 2026-12-17: centre still, grey parts one way,
yellow parts the other): assets/ui/cursor/crosshair_<size>_<layer>.png with layer
  centre  the yellow crosshair circle, ticks, centre dot (and the dashed ring at large sizes)
  ring    the grey bolted steel ring
  plates  the three yellow plates and the thin yellow arcs between them
Each layer has its own ink edge, so it still reads while the others turn. crosshair_preview.png is
the three put together, at 512 px.

Simplified for a small cursor: wear is a few bold rust and bare-steel chips (art-direction.md, "wear
as bold shapes, not noise"), every shape has a black ink edge so it reads on the black floor and on
bright scan points, and the fine dashed ring of the reference is left out at sizes under 96 px.
Drawn at SUPERSAMPLE times the size and scaled down. Colours are data/ui.json hazard, rust,
rust_dark, steel. Own work, CC0.
Usage: python3 tools/gen_cursor.py   (needs Pillow)
"""
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "ui" / "cursor"
SIZES = [32, 48, 64, 96, 128]
PREVIEW_SIZE = 512
SUPERSAMPLE = 8
MAX_WORK_PX = 2048                     # cap on the drawing size (the preview is drawn at 4x)

HAZARD = (240, 178, 10, 255)       # ui.json hazard
HAZARD_HI = (255, 206, 60, 255)    # lit top edge of a plate
RUST = (140, 74, 31, 255)          # art-direction UI rust
RUST_DARK = (58, 28, 12, 255)      # ui.json rust_dark
STEEL = (85, 87, 77, 255)          # ui.json steel
STEEL_HI = (138, 140, 128, 255)
INK = (8, 7, 5, 255)

# Shapes in units of the cursor radius (1.0 = the edge of the image, less the ink margin).
PLATE_ANGLES = [-90.0, 30.0, 150.0]   # screen degrees, 0 = right, clockwise (y down)
PLATE_SPAN = 44.0                     # degrees each big plate covers at its outer edge
PLATE_R = (0.60, 0.97)
ARC_R = (0.78, 0.90)                  # the thin outer ring arcs between plates
ARC_GAP = 4.0                         # degrees left clear between a plate and an arc
STEEL_R = (0.54, 0.64)                # the bolted inner steel ring
CROSS_R = 0.30                        # the yellow crosshair circle (centre line)
CROSS_W = 0.075
TICK_IN = 0.14
TICK_OUT = 0.46
TICK_W = 0.075
DOT_R = 0.07
DASH_R = 0.17                         # the fine dashed ring (large sizes only)
INK_W = 0.035                         # black ink edge round every shape (share of the radius)
INK_MIN_PX = 1.0                      # at least one pixel of ink at the final size
INK_MID_SCALE = 4                     # the ink is grown at this many times the final size
INK_MID_MAX_SIZE = 128
DASH_MIN_SIZE = 96


def polar(cx: float, cy: float, r: float, deg: float) -> tuple:
    a = math.radians(deg)
    return (cx + r * math.cos(a), cy + r * math.sin(a))


def sector(cx, cy, r0, r1, a0, a1, steps=32, inner_flat=False):
    """An annular sector as a polygon. inner_flat: a straight inner edge (the plates' chord)."""
    pts = [polar(cx, cy, r1, a0 + (a1 - a0) * i / steps) for i in range(steps + 1)]
    if inner_flat:
        pts += [polar(cx, cy, r0, a1), polar(cx, cy, r0, a0)]
    else:
        pts += [polar(cx, cy, r0, a1 - (a1 - a0) * i / steps) for i in range(steps + 1)]
    return pts


def blob(cx, cy, r, seed, points=11):
    """A ragged rust patch: a circle with a fixed wobble per point (no randomness between runs)."""
    pts = []
    for i in range(points):
        wobble = 0.55 + 0.45 * abs(math.sin(seed * 12.9898 + i * 78.233))
        a = 360.0 * i / points
        pts.append(polar(cx, cy, r * wobble, a))
    return pts


def layer(size):
    return Image.new("RGBA", (size, size), (0, 0, 0, 0))


def mask_of(img):
    return img.split()[3]


def paint_clipped(base, clip_mask, draw_fn):
    """Draws with draw_fn on a new layer and pastes it on base only where clip_mask is set."""
    tmp = layer(base.size[0])
    draw_fn(ImageDraw.Draw(tmp))
    alpha = ImageChops.multiply(mask_of(tmp), clip_mask)
    base.paste(tmp, (0, 0), alpha)


def bolt(d, x, y, r):
    d.ellipse([x - r, y - r, x + r, y + r], fill=STEEL_HI, outline=INK, width=max(1, int(r * 0.45)))


LAYERS = ["ring", "plates", "centre"]   # back to front


def build_layers(size: int) -> dict:
    """The three layers at `size` px, each a square image centred on the hotspot."""
    s = min(size * SUPERSAMPLE, MAX_WORK_PX)
    c = s / 2.0
    R = s / 2.0 * (1.0 - INK_W * 1.4)
    ring = layer(s)
    d = ImageDraw.Draw(ring)

    # Inner steel ring with bolts.
    d.ellipse([c - STEEL_R[1] * R, c - STEEL_R[1] * R, c + STEEL_R[1] * R, c + STEEL_R[1] * R], fill=STEEL)
    d.ellipse([c - STEEL_R[0] * R, c - STEEL_R[0] * R, c + STEEL_R[0] * R, c + STEEL_R[0] * R], fill=(0, 0, 0, 0))

    # Thin ring arcs between the plates (yellow with a steel end cap each side).
    arcs = layer(s)
    da = ImageDraw.Draw(arcs)
    half = PLATE_SPAN / 2.0
    for i, a in enumerate(PLATE_ANGLES):
        b = PLATE_ANGLES[(i + 1) % len(PLATE_ANGLES)]
        if b < a:
            b += 360.0
        a0, a1 = a + half + ARC_GAP, b - half - ARC_GAP
        da.polygon(sector(c, c, ARC_R[0] * R, ARC_R[1] * R, a0, a1), fill=HAZARD)
        cap = 7.0
        da.polygon(sector(c, c, ARC_R[0] * R * 0.97, ARC_R[1] * R * 1.03, a0, a0 + cap, 6), fill=STEEL)
        da.polygon(sector(c, c, ARC_R[0] * R * 0.97, ARC_R[1] * R * 1.03, a1 - cap, a1, 6), fill=STEEL)
    # Wear on the arcs: a bare steel stretch on each.
    arc_mask = mask_of(arcs)

    def arc_wear(dd):
        for a in PLATE_ANGLES:
            m = a + 60.0
            dd.polygon(sector(c, c, ARC_R[0] * R, (ARC_R[0] + 0.06) * R, m - 10.0, m + 6.0), fill=STEEL)
    paint_clipped(arcs, arc_mask, arc_wear)
    outer = layer(s)
    outer.alpha_composite(arcs)

    # The three big plates: hazard yellow, a lit outer lip, bold rust and chipped steel.
    plates = layer(s)
    dp = ImageDraw.Draw(plates)
    for a in PLATE_ANGLES:
        dp.polygon(sector(c, c, PLATE_R[0] * R, PLATE_R[1] * R, a - half, a + half, inner_flat=True), fill=HAZARD)
    plate_mask = mask_of(plates)

    def plate_wear(dd):
        for k, a in enumerate(PLATE_ANGLES):
            # Lit lip along the outer edge.
            dd.polygon(sector(c, c, (PLATE_R[1] - 0.05) * R, PLATE_R[1] * R, a - half, a + half), fill=HAZARD_HI)
            # A rust patch spreading from one corner, a darker core inside it.
            side = -1 if k % 2 == 0 else 1
            cx_, cy_ = polar(c, c, 0.84 * R, a + side * half * 0.62)
            dd.polygon(blob(cx_, cy_, 0.17 * R, k), fill=RUST)
            dd.polygon(blob(cx_, cy_, 0.07 * R, k + 7), fill=RUST_DARK)
            # Chipped paint showing steel on the other inner corner.
            px, py = polar(c, c, 0.66 * R, a - side * half * 0.55)
            rp = 0.09 * R
            dd.polygon([(px - rp, py), (px, py - rp * 0.7), (px + rp * 0.9, py + rp * 0.2), (px - rp * 0.2, py + rp)],
                       fill=STEEL)
    paint_clipped(plates, plate_mask, plate_wear)
    outer.alpha_composite(plates)

    # Bolts: two on each plate's outer corners (they turn with the plates), three on the steel ring
    # between plates (they turn with the ring).
    plate_bolts = ImageDraw.Draw(outer)
    ring_bolts = ImageDraw.Draw(ring)
    br = 0.045 * R
    for a in PLATE_ANGLES:
        for side in (-1, 1):
            x, y = polar(c, c, 0.88 * R, a + side * half * 0.72)
            bolt(plate_bolts, x, y, br)
        for off in (40.0, 60.0, 80.0):
            x, y = polar(c, c, (STEEL_R[0] + STEEL_R[1]) / 2.0 * R, a + off)
            bolt(ring_bolts, x, y, br * 0.75)

    # The crosshair: circle, four ticks, centre dot.
    cross = layer(s)
    dc = ImageDraw.Draw(cross)
    cw = CROSS_W * R
    dc.ellipse([c - CROSS_R * R - cw / 2, c - CROSS_R * R - cw / 2, c + CROSS_R * R + cw / 2, c + CROSS_R * R + cw / 2],
               outline=HAZARD, width=int(cw))
    tw = TICK_W * R / 2.0
    for deg in (0, 90, 180, 270):
        x0, y0 = polar(c, c, TICK_IN * R, deg)
        x1, y1 = polar(c, c, TICK_OUT * R, deg)
        if deg in (0, 180):
            dc.rectangle([min(x0, x1), c - tw, max(x0, x1), c + tw], fill=HAZARD)
        else:
            dc.rectangle([c - tw, min(y0, y1), c + tw, max(y0, y1)], fill=HAZARD)
    dr = DOT_R * R
    dc.ellipse([c - dr, c - dr, c + dr, c + dr], fill=HAZARD)
    if size >= DASH_MIN_SIZE:
        for k in range(8):
            a0 = k * 45.0 + 8.0
            dc.arc([c - DASH_R * R, c - DASH_R * R, c + DASH_R * R, c + DASH_R * R], a0, a0 + 28.0,
                   fill=HAZARD, width=int(0.025 * R))
    return {"ring": inked(ring, size), "plates": inked(outer, size), "centre": inked(cross, size)}


def inked(shapes: Image.Image, size: int) -> Image.Image:
    """shapes (at the drawing size) with a black ink edge under it, scaled down to `size`."""
    s = shapes.size[0]
    # Ink edge: the union of every shape, grown by INK_PX (at the final size) in black underneath.
    # Grown at a middle size (a wide MaxFilter at the drawing size is far too slow), so the ink
    # stays a thin line and never fills the see-through middle.
    mid_scale = INK_MID_SCALE if size <= INK_MID_MAX_SIZE else 1
    mid = size * mid_scale
    ink_px = max(INK_MIN_PX, size * INK_W / 2.0)
    kernel = 2 * max(1, round(ink_px * mid_scale)) + 1
    ink_alpha = mask_of(shapes).resize((mid, mid), Image.BOX).point(lambda v: 255 if v > 40 else 0)
    ink_alpha = ink_alpha.filter(ImageFilter.MaxFilter(kernel)).resize((s, s), Image.BILINEAR)
    out = Image.new("RGBA", (s, s), INK[:3] + (0,))
    out.putalpha(ink_alpha)
    out.alpha_composite(shapes)
    return out.resize((size, size), Image.LANCZOS)


def flatten(layers: dict) -> Image.Image:
    out = layer(layers[LAYERS[0]].size[0])
    for name in LAYERS:
        out.alpha_composite(layers[name])
    return out


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("crosshair_*.png"):
        old.unlink()
    for size in SIZES:
        for name, img in build_layers(size).items():
            img.save(OUT / f"crosshair_{size}_{name}.png")
    flatten(build_layers(PREVIEW_SIZE)).save(OUT / "crosshair_preview.png")
    print("wrote crosshair_<size>_{%s}.png for sizes %s and crosshair_preview.png to %s"
          % (",".join(LAYERS), SIZES, OUT))


if __name__ == "__main__":
    main()
