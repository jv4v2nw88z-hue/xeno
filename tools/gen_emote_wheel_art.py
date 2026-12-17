"""Builds the emote wheel's flat 2D art from Brian's reference picture (2026-12-17).

Brian asked for the wheel to look much closer to docs/references/emote-wheel-reference.jpg and said
it needn't be a 3D object, so the wheel is now his picture's own art, cut apart into layers:

  plate.webp    the metal wheel with every figure, name and the lit slot's amber taken out, so no
                slot is lit (the game lights the hovered slot itself);
  figures.webp  the six white figures with their warm glow, on a clear background, same frame;
  layout.json   each slot's figure box in frame units (-1..1 across the frame, y down), printed
                for checking against data/emotes.json.

The hovered slot's amber is the plate's brightness times data/emotes.json wheel.lit_tint (fitted on
the reference's lit FLAIR slot, then tuned by eye against it).

The names, the title, the hint bar and the lit slot's brackets and hint are drawn by the game
(scripts/ui/emote_wheel.gd) so they stay sharp and can show the bound keys.

Run from the repo root:  python3 tools/gen_emote_wheel_art.py [reference.png]
The committed art was made from Brian's original PNG (1344 x 756, not in the repo); the docs JPEG is
the same picture compressed, so it gives nearly but not exactly the same files.
Needs numpy, opencv-python-headless and scipy.
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np
from scipy import ndimage as ndi

REF = Path(sys.argv[1] if len(sys.argv) > 1 else "docs/references/emote-wheel-reference.jpg")
OUT = Path("assets/ui/emote_wheel")
# Measured on the reference (1344 x 756): the wheel's centre, the half size of the square frame the
# layers are cut to, and the radii of the slots' band (inner hazard ring to outer hazard ring).
CENTRE = (672.0, 380.0)
FRAME_HALF = 362
BAND_INNER = 97.0
BAND_OUTER = 299.0
# Names reach a little past the band (THRILLER's last letter): the patches go this far out.
PATCH_OUTER = 308.0
# The reference's own "LEFT CLICK TO ACTIVATE" box on the lit slot (x0, y0, x1, y1): not a figure.
HINT_BOX = (784, 218, 874, 258)
# The blur that matches each patch's brightness to the metal round it.
MATCH_SIGMA = 10.0
OUT_SIZE = 1024
SLOT_COUNT = 6
SPAN = 360.0 / SLOT_COUNT
# Wedge k spans [k * SPAN, (k + 1) * SPAN) degrees clockwise from straight up.
WEDGE_NAMES = ["flair", "thriller", "robot", "salsa", "twerk", "backflip"]
LIT = 0
# The wedge whose clean metal stands in for the lit one (turned one slot clockwise).
LIT_SOURCE = 5
# The dark outline round the wheel's silhouette, and the figures' and names' cream ink.
OUTLINE_LUM = 22
INK_LUM = 165
INK_SAT = 100
MIN_SPECK = 6
# Pixels round the ink that are cleared off the plate (its glow), and the feather of each patch.
CLEAR_PX = 12
FEATHER_PX = 3
# How far apart two bits of ink may be and still be one figure (a figure's loose hand, say).
JOIN_PX = 6
# The figures' glow: its blur and strength, and its colour (BGR).
GLOW_SIGMA = 5.0
GLOW_ALPHA = 0.55
GLOW_BGR = (110, 190, 255)
SHARPEN = 0.45


def wheel_geometry(shape):
    h, w = shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    dx, dy = xx - CENTRE[0], yy - CENTRE[1]
    radius = np.hypot(dx, dy)
    angle = np.degrees(np.arctan2(dx, -dy)) % 360.0
    return radius, angle


def rotate(img, clockwise_deg, interp=cv2.INTER_LINEAR):
    m = cv2.getRotationMatrix2D(CENTRE, -clockwise_deg, 1.0)
    return cv2.warpAffine(img, m, (img.shape[1], img.shape[0]), flags=interp, borderMode=cv2.BORDER_REFLECT)


def main() -> None:
    img = cv2.imread(str(REF))
    if img is None:
        sys.exit(f"can't read {REF}")
    lum = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    sat = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)[..., 1]
    radius, angle = wheel_geometry(img.shape)
    wedge = np.floor(angle / SPAN).astype(int) % SLOT_COUNT
    band = (radius >= BAND_INNER) & (radius <= BAND_OUTER)

    # The wheel's silhouette: everything the background can't reach without crossing the outline.
    labels, _ = ndi.label(lum >= OUTLINE_LUM)
    outside = set(np.unique(labels[radius > FRAME_HALF + 20])) - {0}
    silhouette = ~np.isin(labels, list(outside)) & (radius < FRAME_HALF)
    silhouette = ndi.binary_opening(ndi.binary_fill_holes(silhouette), iterations=2)
    parts, _ = ndi.label(silhouette)
    silhouette = parts == np.argmax(np.bincount(parts[parts > 0]))

    # The cream ink (figures and names) inside the slots' band.
    ink = (lum > INK_LUM) & (sat < INK_SAT) & (radius > BAND_INNER + 3) & (radius < PATCH_OUTER)
    yy, xx = np.mgrid[0:lum.shape[0], 0:lum.shape[1]]
    ink &= ~((xx >= HINT_BOX[0]) & (xx <= HINT_BOX[2]) & (yy >= HINT_BOX[1]) & (yy <= HINT_BOX[3]))
    lab, n = ndi.label(ink)
    sizes = ndi.sum(ink, lab, range(1, n + 1))
    ink = np.isin(lab, np.where(sizes >= MIN_SPECK)[0] + 1)
    clear = ndi.binary_dilation(ink, iterations=CLEAR_PX)

    # Plate: patch each slot's ink with the same spot of another slot, turned onto it.
    plate = img.copy()
    filled = np.zeros(lum.shape, bool)
    for k in range(SLOT_COUNT):
        if k == LIT:
            continue
        todo = clear & (wedge == k) & (radius >= BAND_INNER) & (radius <= PATCH_OUTER)
        order = sorted((j for j in range(SLOT_COUNT) if j not in (k, LIT)),
                       key=lambda j: min((k - j) % SLOT_COUNT, (j - k) % SLOT_COUNT))
        for j in order:
            src = rotate(img, (k - j) * SPAN)
            src_clear = rotate(clear.astype(np.uint8), (k - j) * SPAN, cv2.INTER_NEAREST) > 0
            take = todo & ~src_clear & ~filled
            plate[take] = src[take]
            filled |= take
        rest = (todo & ~filled).astype(np.uint8)
        if rest.any():
            plate = cv2.inpaint(plate, rest * 255, 5, cv2.INPAINT_TELEA)
            filled |= rest > 0
    # The reference is darker round its figures, so a patch from another slot can show as a
    # light or dark blot: shift each patch's local brightness to the metal just round it.
    keep = (~filled).astype(np.float32)
    def local_mean(a, w):
        num = cv2.GaussianBlur(a * w[..., None], (0, 0), MATCH_SIGMA)
        den = cv2.GaussianBlur(w, (0, 0), MATCH_SIGMA)[..., None]
        return num / np.maximum(den, 1e-3), den
    around, _ = local_mean(plate.astype(np.float32), keep)
    for _ in range(3):
        # Spread the surround inward so deep inside a patch it still has a value.
        spread, den = local_mean(around, keep + (1 - keep) * 0.0)
        around = np.where((keep[..., None] > 0), around, spread)
        keep = np.maximum(keep, (den[..., 0] > 0.05).astype(np.float32))
    inside, _ = local_mean(plate.astype(np.float32), filled.astype(np.float32))
    fixed = np.clip(plate + (around - inside) * filled[..., None], 0, 255)
    plate = fixed.astype(np.uint8)
    feather = np.clip(ndi.distance_transform_edt(filled) / FEATHER_PX, 0.0, 1.0)[..., None]
    plate = (img * (1 - feather) + plate * feather).astype(np.uint8)

    # The lit slot: the clean metal of LIT_SOURCE, turned onto it.
    turned = rotate(plate, (LIT - LIT_SOURCE) * SPAN)
    lit_band = band & (wedge == LIT)
    lit_area = lit_band | (band & ((angle > 360.0 - 1.0) | ((angle >= SPAN) & (angle < SPAN + 1.0))))
    soft = cv2.GaussianBlur(lit_area.astype(np.float32), (0, 0), 1.0)[..., None]
    plate = (plate * (1 - soft) + turned * soft).astype(np.uint8)

    # Figures: each slot's biggest ink cluster, closed so its dark line art stays in, with a glow.
    near = ndi.binary_dilation(ink, iterations=JOIN_PX)
    groups, gn = ndi.label(near)
    figures_mask = np.zeros(lum.shape, bool)
    layout = {}
    for k in range(SLOT_COUNT):
        ids = [g for g in range(1, gn + 1) if np.any((groups == g) & (wedge == k) & ink)]
        if not ids:
            continue
        sizes = {g: int(np.sum((groups == g) & ink)) for g in ids}
        fig_id = max(sizes, key=sizes.get)
        body = (groups == fig_id) & ink
        body = ndi.binary_closing(body, iterations=3) | body
        holes = ndi.binary_fill_holes(body) & ~body
        hl, hn = ndi.label(holes)
        hs = ndi.sum(holes, hl, range(1, hn + 1))
        body |= np.isin(hl, np.where(hs < 60)[0] + 1)
        body = ndi.binary_dilation(body, iterations=1)
        figures_mask |= body
        ys, xs = np.where(body)
        entry = {"figure_box": [round((xs.min() - CENTRE[0]) / FRAME_HALF, 3), round((ys.min() - CENTRE[1]) / FRAME_HALF, 3),
                                round((xs.max() - CENTRE[0]) / FRAME_HALF, 3), round((ys.max() - CENTRE[1]) / FRAME_HALF, 3)]}
        layout[WEDGE_NAMES[k]] = entry

    # Figure colour: the five unlit figures as they are; the lit one (tinted amber by its slot)
    # recoloured from its brightness with the others' brightness -> colour ramp.
    fig_rgb = img.copy()
    unlit = figures_mask & (wedge != LIT)
    by_l = np.zeros((256, 3), np.float32)
    for v in range(256):
        sel = unlit & (lum == v)
        by_l[v] = img[sel].mean(0) if sel.any() else np.nan
    for c in range(3):
        col = by_l[:, c]
        good = ~np.isnan(col)
        by_l[:, c] = np.interp(np.arange(256), np.where(good)[0], col[good])
    lit_fig = figures_mask & (wedge == LIT)
    fig_rgb[lit_fig] = by_l[lum[lit_fig]].astype(np.uint8)
    mask_f = cv2.GaussianBlur(figures_mask.astype(np.float32), (0, 0), 0.6)
    glow = cv2.GaussianBlur(figures_mask.astype(np.float32), (0, 0), GLOW_SIGMA) * GLOW_ALPHA
    glow_rgb = np.empty_like(img, dtype=np.float32)
    glow_rgb[:] = GLOW_BGR
    alpha = mask_f + glow * (1 - mask_f)
    rgb = (fig_rgb * mask_f[..., None] + glow_rgb * (glow * (1 - mask_f))[..., None]) / np.maximum(alpha, 1e-4)[..., None]

    def frame(a):
        cx, cy = int(CENTRE[0]), int(CENTRE[1])
        return a[cy - FRAME_HALF:cy + FRAME_HALF, cx - FRAME_HALF:cx + FRAME_HALF]

    def upscale(a):
        big = cv2.resize(a, (OUT_SIZE, OUT_SIZE), interpolation=cv2.INTER_LANCZOS4)
        return big

    def sharpen(bgr):
        blur = cv2.GaussianBlur(bgr, (0, 0), 1.2)
        return cv2.addWeighted(bgr, 1 + SHARPEN, blur, -SHARPEN, 0)

    OUT.mkdir(parents=True, exist_ok=True)
    sil = cv2.GaussianBlur(silhouette.astype(np.float32), (0, 0), 0.7)
    plate_rgba = np.dstack([sharpen(upscale(frame(plate))), np.clip(upscale(frame(sil)) * 255, 0, 255).astype(np.uint8)])
    fig_rgba = np.dstack([sharpen(upscale(frame(np.clip(rgb, 0, 255).astype(np.uint8)))),
                          np.clip(upscale(frame(alpha)) * 255, 0, 255).astype(np.uint8)])
    cv2.imwrite(str(OUT / "plate.webp"), plate_rgba, [cv2.IMWRITE_WEBP_QUALITY, 92])
    cv2.imwrite(str(OUT / "figures.webp"), fig_rgba, [cv2.IMWRITE_WEBP_QUALITY, 92])
    (OUT / "layout.json").write_text(json.dumps(layout, indent=1) + "\n")
    print(json.dumps(layout, indent=1))


if __name__ == "__main__":
    main()
