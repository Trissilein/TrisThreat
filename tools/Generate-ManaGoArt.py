"""Builds the ManaGo textures into Assets/ (reproducible, needs: pip install pillow numpy).

ManaGoRing.tga      128x128 bubble socket: the old ManaGoBezel.tga with its opaque black bore cut out (alpha 0)
ManaGoWell.tga      128x128 dark recess under the lens (shows through when the bubble is greyed out)
ManaGoLens.tga      128x128 white sphere body, tinted in game with SetVertexColor (the mana color)
ManaGoShade.tga     128x128 black radial shading: dark rim, dark lower right, shadow cast by the ring
ManaGoGloss.tga     128x128 white highlight, drawn with ADD: crescent top left, specular dot, soft rim light
ManaGoBarTrack.tga  256x32  bar track: steel rim, dark navy inside, inner shadow (+ ...V.tga for a vertical bar)
ManaGoBarFill.tga   256x32  bar fill, luminance gradient, tinted mana blue in game
ManaGoBarGloss.tga  256x32  glass sheen over the whole bar interior
ManaGoControls.tga  512x256 4x4 grid of 128x64 cells (capsule buttons, drawn 36x18 at a constant on-screen size): 0 capsule, 1 hover glow, 2 plus, 3 x,
                    4 resize grip, 5 lock, 6 bar-position glyph, 7 name-position glyph, 8 marker dot (center 64x64)
ManaGoFlash.tga     128x128 low-mana flash: white-hot core, red halo (ADD, shown 1.5x the bubble size)
32-bit uncompressed top-left TGA, power-of-two, straight alpha. Edges are 4x supersampled.
"""
import os
import struct
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Assets")
SS = 4
PX = 1.0                      # sheet px per drawing unit: edge() widths are measured in sheet px (controls draw at PX = 2)
CX, CY = 63.4, 63.7           # center of the bezel's bore (measured on the old bezel)
LENS_R = 47.6                 # a hair wider than the bore (46.5): the ring covers the overlap


def grid(w, h):
    ys, xs = np.mgrid[0:h * SS, 0:w * SS]
    return (xs + 0.5) / SS, (ys + 0.5) / SS


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def edge(d):
    """Anti-aliased coverage from a signed distance in px (positive = inside)."""
    return np.clip(d * PX * SS * 0.5 + 0.5, 0.0, 1.0)


def finish(rgb, alpha, w, h, bleed=(1.0, 1.0, 1.0)):
    rgb = np.broadcast_to(rgb, (h * SS, w * SS, 3)) if rgb.ndim == 3 else np.repeat(rgb[..., None], 3, axis=2)
    premult = (rgb * alpha[..., None]).reshape(h, SS, w, SS, 3).mean(axis=(1, 3))
    cover = alpha.reshape(h, SS, w, SS).mean(axis=(1, 3))
    safe = np.maximum(cover, 1e-6)[..., None]
    out = np.where(cover[..., None] > 1e-6, premult / safe, np.array(bleed))  # transparent texels keep the layer's color
    return np.clip(np.dstack([out, cover]), 0, 1)


def write_tga(name, rgba):
    h, w = rgba.shape[:2]
    data = (rgba * 255 + 0.5).astype(np.uint8)
    bgra = data[..., [2, 1, 0, 3]]
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8 | 0x20)
    with open(os.path.join(ASSETS, name), "wb") as fh:
        fh.write(header + bgra.tobytes())
    print("wrote", name, w, "x", h)


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------------------------------------- bubble
def ring():
    img = np.array(Image.open(os.path.join(ROOT, "tools", "art", "ManaGoBezel.tga")).convert("RGBA")).astype(np.float64)
    h, w = img.shape[:2]
    dark = img[..., :3].sum(-1) < 40
    seen = np.zeros((h, w), bool)
    queue = deque([(h // 2, w // 2)])
    seen[h // 2, w // 2] = True
    while queue:
        y, x = queue.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and dark[ny, nx]:
                seen[ny, nx] = True
                queue.append((ny, nx))
    hole = Image.fromarray((seen * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    hole = np.array(hole).astype(np.float64) / 255.0
    img[..., 3] *= 1.0 - hole
    return img / 255.0


def lens():
    w = h = 128
    x, y = grid(w, h)
    d = np.hypot(x - CX, y - CY)
    a = edge(LENS_R - d)
    rim = smooth(0.0, 1.0, d / LENS_R)
    diag = smooth(-60, 70, (x - CX) + (y - CY))
    lum = 1.0 - 0.18 * rim - 0.16 * diag
    return finish(lum, a, w, h, bleed=(1, 1, 1))


def well():
    w = h = 128
    x, y = grid(w, h)
    d = np.hypot(x - CX, y - CY)
    a = edge(LENS_R + 1.6 - d)
    t = smooth(0, 1, d / (LENS_R + 1.6))
    rgb = np.stack([lerp(0.050, 0.020, t), lerp(0.075, 0.030, t), lerp(0.115, 0.050, t)], axis=-1)
    return finish(rgb, a, w, h, bleed=(0, 0, 0))


def shade():
    w = h = 128
    x, y = grid(w, h)
    d = np.hypot(x - CX, y - CY)
    inside = edge(LENS_R - d)
    r = d / LENS_R
    rim = smooth(0.58, 1.0, r) ** 1.35 * 0.58
    body = smooth(0.15, 1.25, np.hypot(x - (CX - 16), y - (CY - 18)) / LENS_R) * 0.26
    nx, ny = (x - CX) / np.maximum(d, 1e-6), (y - CY) / np.maximum(d, 1e-6)
    toward_light = np.clip(0.5 - 0.5 * (nx + ny) / 1.4142, 0, 1)      # 1 at the upper left rim
    cast = 0.50 * toward_light * np.exp(-(LENS_R - d) / 3.4)          # the ring throws a shadow on the lens
    a = 1 - (1 - rim) * (1 - body) * (1 - cast)
    return finish(np.zeros((h * SS, w * SS)), np.clip(a, 0, 0.85) * inside, w, h, bleed=(0, 0, 0))


def gloss():
    w = h = 128
    x, y = grid(w, h)
    d = np.hypot(x - CX, y - CY)
    inside = edge(LENS_R - 2.2 - d)
    def soft_disc(cx, cy, rad, feather):
        return 1 - smooth(rad - feather, rad + feather, np.hypot(x - cx, y - cy))
    crescent = soft_disc(CX + 1, CY - 4, 41.5, 1.1) * (1 - soft_disc(CX + 11, CY + 12, 42.5, 1.6))
    fade = 1 - 0.78 * smooth(28, 84, y)
    a1 = 0.72 * crescent * fade
    dome = 0.12 * (1 - smooth(34, 96, y)) * edge(LENS_R - 4 - d)
    # specular dot, tilted ellipse
    ex, ey = x - 47.0, y - 36.5
    ca, sa = np.cos(-0.62), np.sin(-0.62)
    u, v = ex * ca - ey * sa, ex * sa + ey * ca
    dot = 0.95 * np.exp(-((u / 5.8) ** 2 + (v / 3.2) ** 2) * 1.6)
    # soft reflected light along the lower right rim
    rim_light = soft_disc(CX, CY, 43.2, 1.3) * (1 - soft_disc(CX - 3.2, CY - 3.2, 42.0, 1.4))
    rim_light = 0.30 * rim_light * smooth(-10, 55, (x - CX) + (y - CY))
    a = 1 - (1 - a1 * inside) * (1 - dome) * (1 - dot * inside) * (1 - rim_light)
    return finish(np.ones((h * SS, w * SS)), np.clip(a, 0, 1), w, h, bleed=(1, 1, 1))


# ------------------------------------------------------------------------------------------------- bar
BAR_W, BAR_H = 256, 32


def rrect(x, y, x0, y0, x1, y1, rad):
    """Signed distance (positive inside) of a rounded rectangle."""
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hw, hh = (x1 - x0) / 2 - rad, (y1 - y0) / 2 - rad
    qx, qy = np.abs(x - cx) - hw, np.abs(y - cy) - hh
    outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    inner = np.minimum(np.maximum(qx, qy), 0)
    return rad - (outside + inner)


def bar_track():
    w, h = BAR_W, BAR_H
    x, y = grid(w, h)
    outer = rrect(x, y, 0, 0, w, h, 11.5)
    a = edge(outer)
    border = 4.4                     # ~1.2 px in game at the 72 x 9 size
    inner = rrect(x, y, border, border, w - border, h - border, 7.4)
    in_mask = edge(inner)
    t = y / h
    steel = np.stack([lerp(0.52, 0.17, t), lerp(0.58, 0.20, t), lerp(0.68, 0.26, t)], axis=-1)
    steel = steel * (0.75 + 0.25 * smooth(0, 14, x))[..., None] * (0.75 + 0.25 * smooth(0, 14, w - x))[..., None]
    ti = np.clip((y - border) / (h - 2 * border), 0, 1)
    navy = np.stack([lerp(0.020, 0.060, ti), lerp(0.034, 0.100, ti), lerp(0.060, 0.170, ti)], axis=-1)
    shadow = (0.62 * np.exp(-(y - border) / 4.2))[..., None]        # inner shadow under the top rim
    side = (0.38 * (np.exp(-(x - border) / 3.0) + np.exp(-(w - border - x) / 3.0)))[..., None]
    navy = navy * (1 - np.clip(shadow + side, 0, 0.85))
    lip = (0.30 * np.exp(-((h - border - y) / 1.6) ** 2))[..., None] * np.array([0.45, 0.62, 1.0])  # bottom inner glint
    rgb = steel * (1 - in_mask[..., None]) + (navy + lip) * in_mask[..., None]
    return finish(rgb, a, w, h, bleed=(0.1, 0.12, 0.18))


def bar_fill():
    w, h = BAR_W, BAR_H
    x, y = grid(w, h)
    a = edge(rrect(x, y, 0, 0, w, h, 8.0))
    t = y / h
    lum = lerp(1.0, 0.50, smooth(0.05, 1.0, t) ** 0.85)
    lum = lum * (1 - 0.10 * smooth(h * 0.78, h, y))                 # darker bottom edge
    return finish(lum, a, w, h, bleed=(1, 1, 1))


def bar_gloss():
    w, h = BAR_W, BAR_H
    x, y = grid(w, h)
    inside = edge(rrect(x, y, 0, 0, w, h, 8.0))
    top = 0.30 * (1 - smooth(0, h * 0.52, y))                       # glass sheen, upper half
    line = 0.42 * np.exp(-((y - 2.4) / 1.5) ** 2)                   # crisp specular line under the rim
    bottom = 0.20 * smooth(h * 0.55, h, y)                          # dark lower edge
    white = 1 - (1 - top) * (1 - line)
    a_white = white * inside
    a_dark = bottom * inside
    a = 1 - (1 - a_white) * (1 - a_dark)
    k = np.where(a > 1e-6, a_white / np.maximum(a_white + a_dark, 1e-6), 1.0)   # white where the sheen dominates
    rgb = np.repeat(k[..., None], 3, axis=2)
    return finish(rgb, np.clip(a, 0, 1), w, h, bleed=(1, 1, 1))


def vertical(rgba):
    """Same artwork for a vertical bar: the top edge becomes the left edge."""
    return np.ascontiguousarray(np.rot90(rgba, 1))


# ---------------------------------------------------------------------------------------------- controls
K = 2                            # controls sheet resolution: drawing units stay 64 x 32 per cell, the sheet has K px per unit
CELL_W, CELL_H = 64, 32          # capsule cell in drawing units; drawn 36 x 18 px in game (2:1), 128 x 64 texels


def stroke(dist, width):
    return edge(width / 2 - dist)


def seg_dist(px, py, ax, ay, bx, by):
    abx, aby = bx - ax, by - ay
    t_ = np.clip(((px - ax) * abx + (py - ay) * aby) / (abx * abx + aby * aby), 0, 1)
    return np.hypot(px - (ax + t_ * abx), py - (ay + t_ * aby))


def triangle(px, py, a, b, c):
    """Anti-aliased filled triangle (any winding) from the smallest signed edge distance."""
    pts, ds = [a, b, c], []
    area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    sign = 1.0 if area > 0 else -1.0
    for i in range(3):
        (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % 3]
        ln = np.hypot(x1 - x0, y1 - y0)
        ds.append(sign * ((x1 - x0) * (py - y0) - (y1 - y0) * (px - x0)) / ln)
    return edge(np.minimum(np.minimum(ds[0], ds[1]), ds[2]))


def orbit(lx, ly, cx, cy):
    """Small circle (the bubble) inside a clockwise orbit arrow: 'move around the bubble'."""
    r_ring, a0, a1 = 10.4, np.radians(18), np.radians(318)          # arc clockwise (y down) from 18 to 318 degrees
    d = np.hypot(lx - cx, ly - cy)
    ang = np.mod(np.arctan2(ly - cy, lx - cx), 2 * np.pi)
    arc = stroke(np.abs(d - r_ring), 2.5) * ((ang >= a0) & (ang <= a1))
    tip = np.array([cx + r_ring * np.cos(a1), cy + r_ring * np.sin(a1)])
    tan = np.array([-np.sin(a1), np.cos(a1)])                         # direction of travel at the end of the arc
    nor = np.array([np.cos(a1), np.sin(a1)])
    head = triangle(lx, ly, tuple(tip + tan * 4.6), tuple(tip - tan * 1.6 + nor * 4.4), tuple(tip - tan * 1.6 - nor * 4.4))
    hub = edge(4.1 - d)
    return np.maximum(np.maximum(arc, head), hub)


def controls():
    global PX
    PX = K
    try:
        return _controls()
    finally:
        PX = 1.0


def _controls():
    w, h = 4 * CELL_W * K, 4 * CELL_H * K
    x, y = grid(w, h)
    x, y = x / K, y / K                                              # drawing units (cells are 64 x 32)
    lx, ly = (x % CELL_W) - CELL_W / 2, (y % CELL_H) - CELL_H / 2   # cell-local coordinates around the center
    idx = (y // CELL_H).astype(int) * 4 + (x // CELL_W).astype(int)
    rgb = np.ones((h * SS, w * SS, 3))
    alpha = np.zeros((h * SS, w * SS))
    glyph = (1.0, 1.0, 1.0)

    # 0: capsule, dark glass face, steel rim, glass sheen, thin specular line, blue glint on the lower lip
    m = idx == 0
    outer = rrect(lx, ly, -31.2, -15.2, 31.2, 15.2, 15.2)
    face_d = rrect(lx, ly, -28.4, -12.4, 28.4, 12.4, 12.4)
    face = edge(face_d)
    t = np.clip((ly + 15) / 30, 0, 1)[..., None]
    steel = np.concatenate([lerp(0.82, 0.30, t), lerp(0.86, 0.33, t), lerp(0.94, 0.41, t)], axis=-1)
    base = np.concatenate([lerp(0.25, 0.07, t), lerp(0.31, 0.10, t), lerp(0.42, 0.17, t)], axis=-1)
    sheen = (0.20 * (1 - smooth(-12, 3, ly)) * face)[..., None]
    spec = (0.30 * np.exp(-((ly + 9.6) / 1.2) ** 2) * face * smooth(2, 12, face_d))[..., None]
    lip = (0.20 * np.exp(-((ly - 10.2) / 1.5) ** 2) * face)[..., None] * np.array([0.45, 0.62, 1.0])
    col0 = steel * (1 - face[..., None]) + base * face[..., None] + sheen + spec + lip
    rgb[m] = np.clip(col0, 0, 1)[m]
    alpha[m] = edge(outer)[m]

    # 1: hover glow, soft white capsule (drawn ADD)
    m = idx == 1
    rgb[m] = 1
    alpha[m] = (0.25 * smooth(0, 9, rrect(lx, ly, -31.2, -15.2, 31.2, 15.2, 15.2)) ** 0.7)[m]

    # 2 plus, 3 close
    m = idx == 2
    rgb[m] = glyph
    alpha[m] = np.maximum(stroke(seg_dist(lx, ly, -7, 0, 7, 0), 3.6), stroke(seg_dist(lx, ly, 0, -7, 0, 7), 3.6))[m]
    m = idx == 3
    rgb[m] = glyph
    alpha[m] = np.maximum(stroke(seg_dist(lx, ly, -5.6, -5.6, 5.6, 5.6), 3.4), stroke(seg_dist(lx, ly, -5.6, 5.6, 5.6, -5.6), 3.4))[m]

    # 4: resize grip, three diagonal ridges toward the lower right
    m = idx == 4
    a = np.zeros_like(lx)
    for k in (-6.0, 0.0, 6.0):
        a = np.maximum(a, stroke(np.abs(lx + ly - k) / 1.4142, 2.2) * edge(10 - np.abs(lx - ly) / 1.4142))
    rgb[m] = glyph
    alpha[m] = a[m]

    # 5: padlock with a keyhole
    m = idx == 5
    body = edge(rrect(lx, ly, -7.2, -1.2, 7.2, 9.6, 2.2))
    shackle = stroke(np.abs(np.hypot(lx, ly + 1.0) - 4.6), 2.6) * edge(-(ly + 1.0) + 0.4)
    hole = edge(1.7 - np.hypot(lx, ly - 3.8))
    rgb[m] = glyph
    alpha[m] = (np.maximum(body * (1 - hole), shackle))[m]

    # 6 / 7: orbit icon on the left, what moves around the bubble on the right (segmented bar / "Aa")
    ring = orbit(lx, ly, -14.0, 0.0)
    bar_sym = np.zeros_like(lx)
    for i in range(3):
        x0 = 2.4 + i * 8.6
        bar_sym = np.maximum(bar_sym, edge(rrect(lx, ly, x0, -2.9, x0 + 7.2, 2.9, 1.5)))
    name_sym = np.maximum.reduce([
        stroke(seg_dist(lx, ly, 3.4, 6.6, 8.2, -7.0), 2.3), stroke(seg_dist(lx, ly, 8.2, -7.0, 13.0, 6.6), 2.3),
        stroke(seg_dist(lx, ly, 5.2, 2.2, 11.2, 2.2), 2.0),
        stroke(np.abs(np.hypot(lx - 19.6, ly - 2.4) - 3.5), 2.0), stroke(seg_dist(lx, ly, 23.1, -2.2, 23.1, 6.0), 2.0)])
    blue, gold = np.array([0.42, 0.68, 1.0]), np.array([1.0, 0.84, 0.46])
    for cell, sym, tint in ((6, bar_sym, blue), (7, name_sym, gold)):
        m = idx == cell
        a = np.maximum(ring, sym)
        k = (sym / np.maximum(a, 1e-6))[..., None]                     # share of the symbol in the pixel: symbol tinted, orbit white
        rgb[m] = (np.ones(3) * (1 - k) + tint * k)[m]
        alpha[m] = a[m]

    # 8: marker dot (center 32 x 32 of the cell), tinted in game: where the bar / name sits around the bubble
    m = idx == 8
    rgb[m] = 1
    alpha[m] = edge(13.2 - np.hypot(lx, ly))[m]

    return finish(rgb, alpha, w, h, bleed=(1, 1, 1))


def flash():
    """White-hot core, red halo: the low-mana warning, drawn ADD over the bubble. Shown 1.5x the bubble size,
    so the lens/ring edge sits at radius 42 of 64 here."""
    w = h = 128
    x, y = grid(w, h)
    d = np.hypot(x - 64, y - 64)
    core = 0.50 * (1 - smooth(0, 44, d)) ** 0.8                   # fills the bubble
    rimlight = 0.38 * np.exp(-((d - 43) / 8.0) ** 2)               # lights the ring
    halo = 0.62 * np.exp(-((d - 44) / 13.0) ** 2) * smooth(40, 46, d)
    a = np.clip(1 - (1 - core) * (1 - rimlight) * (1 - halo), 0, 1) * (1 - smooth(54, 64, d))
    t = smooth(0, 52, d)[..., None]
    rgb = np.concatenate([lerp(1.0, 1.0, t), lerp(0.88, 0.22, t), lerp(0.80, 0.14, t)], axis=-1)
    return finish(rgb, a, w, h, bleed=(1, 0.3, 0.2))


def main():
    write_tga("ManaGoRing.tga", ring())
    write_tga("ManaGoWell.tga", well())
    write_tga("ManaGoLens.tga", lens())
    write_tga("ManaGoShade.tga", shade())
    write_tga("ManaGoGloss.tga", gloss())
    for name, art in (("ManaGoBarTrack", bar_track()), ("ManaGoBarFill", bar_fill()), ("ManaGoBarGloss", bar_gloss())):
        write_tga(name + ".tga", art)
        write_tga(name + "V.tga", vertical(art))
    write_tga("ManaGoControls.tga", controls())
    write_tga("ManaGoFlash.tga", flash())


if __name__ == "__main__":
    main()
