"""Composites the ManaGo layer stack into a PNG, the way the client stacks it (needs: pillow, numpy).

Usage: py -3.9 tools/Preview-ManaGo.py <out.png>
Bubble at 0/20/45/80/100 %, an unassigned (grey) bubble, a vertical bar, the hover controls, plus a native-size crop.
The blend math follows WoW (BLEND = straight alpha, ADD = src * alpha added), the real client may differ in details.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Assets")
S = 4                                   # preview zoom
BUBBLE, BAR_WIDTH, BAR_HEIGHT, BAR_THICK = 48, 38, 72, 9  # logical px, same constants as ManaGo.lua
BAR_COLOR = (0.16, 0.44, 1.0)
STOPS = [(0.0, (0.95, 0.18, 0.15)), (0.33, (1.0, 0.55, 0.08)), (0.5, (1.0, 0.88, 0.12)),
         (0.66, (0.62, 0.92, 0.22)), (1.0, (0.15, 0.82, 0.30))]   # keep in sync with ManaGo.lua


def ramp(p):
    for (p0, c0), (p1, c1) in zip(STOPS, STOPS[1:]):
        if p <= p1:
            t = (p - p0) / (p1 - p0)
            return tuple(a + (b - a) * t for a, b in zip(c0, c1))
    return STOPS[-1][1]


def load(name, w, h):
    img = Image.open(os.path.join(ASSETS, name)).convert("RGBA").resize((int(round(w)), int(round(h))), Image.LANCZOS)
    return np.asarray(img).astype(np.float64) / 255.0


class Canvas:
    def __init__(self, w, h, bg):
        self.px = np.zeros((h, w, 3)) + np.array(bg)

    def draw(self, tex, x, y, tint=(1, 1, 1), alpha=1.0, mode="BLEND", crop=None):
        th, tw = tex.shape[:2]
        x, y = int(round(x)), int(round(y))
        x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + tw, self.px.shape[1]), min(y + th, self.px.shape[0])
        if x1 <= x0 or y1 <= y0:
            return
        t = tex[y0 - y:y1 - y, x0 - x:x1 - x]
        rgb = t[..., :3] * np.array(tint)
        a = t[..., 3:4] * alpha
        if crop is not None:
            a = a * crop[y0 - y:y1 - y, x0 - x:x1 - x][..., None]
        dst = self.px[y0:y1, x0:x1]
        if mode == "ADD":
            self.px[y0:y1, x0:x1] = np.clip(dst + rgb * a, 0, 1)
        else:
            self.px[y0:y1, x0:x1] = dst * (1 - a) + rgb * a

    def rect(self, x, y, w, h, color, alpha=1.0):
        x0, y0 = int(round(x)), int(round(y))
        x1, y1 = int(round(x + w)), int(round(y + h))
        d = self.px[y0:y1, x0:x1]
        self.px[y0:y1, x0:x1] = d * (1 - alpha) + np.array(color) * alpha

    def image(self):
        return Image.fromarray((np.clip(self.px, 0, 1) * 255 + 0.5).astype(np.uint8))


def bubble(cv, x, y, percent, grey=False, scale=1.0):
    """x, y = top-left of the 48 px bubble, in canvas px. Layers: well, lens, shade, gloss (ADD), ring."""
    size = BUBBLE * S * scale
    tint = (0.5, 0.52, 0.56) if grey else ramp(percent / 100.0)
    cv.draw(load("ManaGoWell.tga", size, size), x, y, alpha=0.55 if grey else 1.0)
    cv.draw(load("ManaGoLens.tga", size, size), x, y, tint=tint, alpha=0.55 if grey else 1.0)
    cv.draw(load("ManaGoShade.tga", size, size), x, y, tint=(0, 0, 0), alpha=0.55 if grey else 1.0)
    cv.draw(load("ManaGoGloss.tga", size, size), x, y, mode="ADD", alpha=0.55 if grey else 1.0)
    cv.draw(load("ManaGoRing.tga", size, size), x, y, alpha=0.7 if grey else 1.0)
    return size


def bar(cv, x, y, fraction, vertical=False, scale=1.0, alpha=1.0):
    """x, y = top-left of the bar box (38 x 9, or 9 x 72)."""
    long_, thick = (BAR_HEIGHT if vertical else BAR_WIDTH) * S * scale, BAR_THICK * S * scale
    w, h = (thick, long_) if vertical else (long_, thick)
    suffix = "V" if vertical else ""
    cv.draw(load("ManaGoBarTrack%s.tga" % suffix, w, h), x, y, alpha=alpha)
    inset = 1 * S * scale
    iw, ih = int(round(w - 2 * inset)), int(round(h - 2 * inset))
    fill = load("ManaGoBarFill%s.tga" % suffix, iw, ih)
    if vertical:                         # fills bottom -> top; the StatusBar crops the texture
        keep = int(round(ih * fraction))
        part = fill[ih - keep:, :] if keep else fill[:0]
        cv.draw(part, x + inset, y + inset + (ih - keep), tint=BAR_COLOR, alpha=alpha)
    else:
        keep = int(round(iw * fraction))
        cv.draw(fill[:, :keep], x + inset, y + inset, tint=BAR_COLOR, alpha=alpha)
    cv.draw(load("ManaGoBarGloss%s.tga" % suffix, iw, ih), x + inset, y + inset, alpha=alpha)
    for third in (1 / 3, 2 / 3):         # divider: dark line plus a light line beside it
        if vertical:
            yy = y + inset + ih * (1 - third)
            cv.rect(x + inset, yy - S * 0.5, iw, S, (0, 0, 0), 0.85 * alpha)
            cv.rect(x + inset, yy - S * 1.5, iw, S, (1, 1, 1), 0.16 * alpha)
        else:
            xx = x + inset + iw * third
            cv.rect(xx - S * 0.5, y + inset, S, ih, (0, 0, 0), 0.85 * alpha)
            cv.rect(xx + S * 0.5, y + inset, S, ih, (1, 1, 1), 0.16 * alpha)


def text(cv, cx, y, label, color, font):
    img = cv.image()
    d = ImageDraw.Draw(img)
    w = d.textlength(label, font=font)
    d.text((cx - w / 2 + S, y + S), label, font=font, fill=(0, 0, 0))
    d.text((cx - w / 2, y), label, font=font, fill=tuple(int(c * 255) for c in color))
    cv.px = np.asarray(img).astype(np.float64) / 255.0


CAP_W, CAP_H, GAP_Y, BADGE_GAP = 36, 18, 1, 5     # keep in sync with ManaGo.lua
FLASH = BUBBLE * 1.5
CELLS = {"plus": 2, "close": 3, "grip": 4, "lock": 5, "bar": 6, "name": 7}
KEYS = {"plus": "plus", "close": "close", "grip": "grip", "lockIcon": "lock", "dockBar": "bar", "dockName": "name"}
DOT = {"top": (0, -1), "right": (1, 0), "bottom": (0, 1), "left": (-1, 0)}  # y down here
CELL_PX_W, CELL_PX_H = 128, 64                         # cell size in ManaGoControls.tga
_sheet = {}


def control_layout(scale):
    """Same numbers as ns.ManaGoControlLayout in ManaGo.lua (logical px, offsets from the bubble center, y up)."""
    radius = BUBBLE * scale / 2
    inner = radius + (BAR_THICK + BADGE_GAP) * scale + 3
    band = 7 * scale + 1
    x, top = inner + CAP_W / 2, band + CAP_H / 2
    third = top + CAP_H + GAP_Y
    slots = {"plus": (-x, top), "lockIcon": (-x, top), "dockBar": (-x, -top), "dockName": (-x, -third),
             "close": (x, top), "grip": (x, -top)}
    return slots, 2 * (inner + CAP_W), 2 * max(radius, third + CAP_H / 2)


def cell_image(cell, w, h, box=None):
    if "img" not in _sheet:
        _sheet["img"] = Image.open(os.path.join(ASSETS, "ManaGoControls.tga")).convert("RGBA")
    col, row = cell % 4, cell // 4
    x0, y0, x1, y1 = box or (0, 0, CELL_PX_W, CELL_PX_H)
    piece = _sheet["img"].crop((col * CELL_PX_W + x0, row * CELL_PX_H + y0, col * CELL_PX_W + x1, row * CELL_PX_H + y1))
    piece = piece.resize((int(round(w)), int(round(h))), Image.LANCZOS)
    return np.asarray(piece).astype(np.float64) / 255.0


def capsule(cv, x, y, key, hot=False, dot=None):
    """One hover capsule at x, y (top-left, canvas px): glass pill, glyph, hover glow (ADD), marker dot."""
    w, h = CAP_W * S, CAP_H * S
    cv.draw(cell_image(0, w, h), x, y)
    cv.draw(cell_image(CELLS[key], w, h), x, y)
    if hot:
        cv.draw(cell_image(1, w, h), x, y, mode="ADD")
    if dot:
        side, tint = dot
        r = 10.4 * CAP_W / 64
        d = 5.2 * S
        cx = x + w / 2 + (-14 * CAP_W / 64 + DOT[side][0] * r) * S
        cy = y + h / 2 + DOT[side][1] * r * S
        cv.draw(cell_image(8, d, d, (32, 0, 96, 64)), cx - d / 2, cy - d / 2, tint=tint)


def hover_demo(cv, cx, cy, scale, bar_side, name_side, label, color, pct=62, hot=None, locked=False):
    """Hovered bubble centered at cx, cy (canvas px) at a bubble scale: bubble, bar and name docked as given,
    capsules at their fixed spots with a constant on-screen size."""
    r = BUBBLE * S * scale / 2
    bubble(cv, cx - r, cy - r, pct, scale=scale)
    vert = bar_side in ("left", "right")
    long_, thick = (BAR_HEIGHT if vert else BAR_WIDTH) * S * scale, BAR_THICK * S * scale
    gap = BADGE_GAP * S * scale
    bx = {"left": cx - r - gap - thick, "right": cx + r + gap}.get(bar_side, cx - long_ / 2)
    by = {"top": cy - r - 4 * S * scale - thick, "bottom": cy + r + 7 * S * scale}.get(bar_side, cy - long_ / 2)
    bar(cv, bx, by, pct / 100.0, vertical=vert, scale=scale)
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", max(6, int(10 * S * scale)))
    except OSError:
        font = ImageFont.load_default()
    tw = ImageDraw.Draw(cv.image()).textlength(label, font=font)
    extra = (thick + gap) if name_side == bar_side else 0
    th = 12 * S * scale
    if name_side == "top":
        tx, ty = cx, cy - r - 3 * S * scale - th - extra
    elif name_side == "bottom":
        tx, ty = cx, cy + r + 4 * S * scale + extra
    elif name_side == "left":
        tx, ty = cx - r - gap - extra - tw / 2, cy - th / 2
    else:
        tx, ty = cx + r + gap + extra + tw / 2, cy - th / 2
    text(cv, tx, ty, label, color, font)
    slots, _, _ = control_layout(scale)
    keys = ["lockIcon"] if locked else ["plus", "close", "dockBar", "dockName", "grip"]
    for key in keys:
        ax, ay = slots[key]
        kind = KEYS[key]
        dot = (bar_side, (0.45, 0.7, 1.0)) if kind == "bar" else (name_side, (1.0, 0.86, 0.5)) if kind == "name" else None
        capsule(cv, cx + ax * S - CAP_W * S / 2, cy - ay * S - CAP_H * S / 2, kind, hot=kind == hot, dot=dot)


def flash(cv, bx, by, strength=1.0):
    """Flash frame at peak: the ManaGoFlash overlay, ADD, 1.5x the bubble, centered on it."""
    size = FLASH * S
    off = (size - BUBBLE * S) / 2
    cv.draw(load("ManaGoFlash.tga", size, size), bx - off, by - off, mode="ADD", alpha=strength)


def main(out):
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 11 * S)
    except OSError:
        font = ImageFont.load_default()
    pad = 24 * S
    cell_w = (BUBBLE + 52) * S
    width = 1180 * S
    height = 530 * S
    cv = Canvas(width, height, (0.30, 0.33, 0.29))
    yy, xx = np.mgrid[0:height, 0:width]                       # a little scene-like backdrop gradient
    cv.px *= (0.75 + 0.25 * (1 - yy / height))[..., None]
    cv.px *= (0.9 + 0.1 * np.sin(xx / 60.0))[..., None]
    classes = [("Brewmaster", (0.0, 1.0, 0.6)), ("Dawnpriest", (1, 1, 1)), ("Lightbringer", (0.96, 0.55, 0.73)),
               ("Rootcaller", (1, 0.49, 0.04)), ("Stormcaller", (0.0, 0.44, 0.87))]
    for i, pct in enumerate((0, 20, 45, 80, 100)):
        cx = pad + i * cell_w + (cell_w - BUBBLE * S) / 2
        by = 60 * S
        name, color = classes[i]
        text(cv, cx + BUBBLE * S / 2, by - 20 * S, name, color, font)
        bubble(cv, cx, by, pct)
        bar(cv, cx + (BUBBLE * S - BAR_WIDTH * S) / 2, by + BUBBLE * S + 7 * S, pct / 100.0)
        text(cv, cx + BUBBLE * S / 2, by + BUBBLE * S + 20 * S, "%d%%" % pct, (0.75, 0.78, 0.85), font)
    # sixth cell: grey unassigned bubble with a vertical bar docked on the right and the hover controls
    cx = pad + 5 * cell_w + 6 * S
    by = 60 * S
    text(cv, cx + BUBBLE * S / 2, by - 20 * S, "Select character", (0.6, 0.6, 0.6), font)
    bubble(cv, cx, by, 0, grey=True)
    bar(cv, cx + BUBBLE * S + 6 * S, by - 8 * S, 0.0, vertical=True, alpha=0.55)
    # lower row (logical px, times S): hover at different bubble scales and docks, flash frames
    cy = 280 * S
    hover_demo(cv, 120 * S, cy, 1, "bottom", "top", "Tris", (0.77, 0.55, 0.9), hot="bar")
    text(cv, 120 * S, 345 * S, "scale 1: bar bottom, name top", (0.75, 0.75, 0.75), font)
    hover_demo(cv, 390 * S, cy, 2, "left", "right", "Tris", (0.77, 0.55, 0.9), hot="name")
    text(cv, 390 * S, 395 * S, "scale 2: bar left, name right (same capsule size)", (0.75, 0.75, 0.75), font)
    hover_demo(cv, 700 * S, cy, 0.5, "top", "left", "Tris", (0.77, 0.55, 0.9), pct=30)
    text(cv, 700 * S, 345 * S, "scale 0.5: bar top, name left", (0.75, 0.75, 0.75), font)
    hover_demo(cv, 900 * S, cy, 1, "right", "bottom", "Tris", (0.77, 0.55, 0.9), locked=True)
    text(cv, 900 * S, 345 * S, "locked", (0.75, 0.75, 0.75), font)
    fx = 1030 * S
    text(cv, fx + BUBBLE * S / 2, 215 * S, "Dawnpriest", (1, 1, 1), font)
    bubble(cv, fx, 235 * S, 18)
    flash(cv, fx, 235 * S)
    bar(cv, fx + (BUBBLE * S - BAR_WIDTH * S) / 2, (235 + BUBBLE + 5) * S, 0.18)
    text(cv, fx + BUBBLE * S / 2, 305 * S, "low-mana flash (peak)", (0.75, 0.75, 0.75), font)

    img = cv.image()
    # native size strip (S = 1), nearest-neighbour zoom 2 so it is visible
    native = Canvas(3 * 84 + 190, 120, (0.30, 0.33, 0.29))
    globals()["S"] = 1
    for i, pct in enumerate((10, 40, 75)):
        bubble(native, 8 + i * 84, 14, pct)
        bar(native, 8 + i * 84 - 12, 14 + BUBBLE + 5, pct / 100.0)
    hover_demo(native, 8 + 3 * 84 + 70, 14 + BUBBLE // 2 + 12, 1, "bottom", "top", "Tris", (0.77, 0.55, 0.9))
    globals()["S"] = 4
    nimg = native.image().resize((native.px.shape[1] * 2, native.px.shape[0] * 2), Image.NEAREST)
    img.paste(nimg, (10 * S, 430 * S))
    text_img = ImageDraw.Draw(img)
    text_img.text((10 * S, 418 * S), "native 1x (zoom 2, nearest)", font=font, fill=(190, 190, 190))
    img.save(out)
    print("wrote", out, img.size)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "manago-preview.png")
