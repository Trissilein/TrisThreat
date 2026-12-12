"""Builds Assets/Arrow.tga (reproducible, needs: pip install pillow numpy).

Arrow.tga  64x64 chevron pointing right (">"): near-white body, dark outline, transparent elsewhere.
           Tinted in game with SetVertexColor (the dark outline stays dark); the left-hand arrow is this texture
           mirrored with SetTexCoord. Drawn at 20 px x scale.
32-bit uncompressed top-left TGA, power-of-two, straight alpha. Edges are 4x supersampled.
"""
import os
import struct

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Assets")
SIZE, SS = 64, 4
OUTLINE_RGB = np.array([0.04, 0.04, 0.06])
# Chevron centre line (64 px sheet): upper arm, tip, lower arm; the tip nearly touches the right edge (Distance 0 = at the bar). Body half-width and outline width in px.
POINTS = [(23.0, 12.0), (49.0, 32.0), (23.0, 52.0)]
HALF, OUTLINE = 6.5, 3.0


def distance_to_polyline(xs, ys, points):
    best = np.full(xs.shape, np.inf)
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        dx, dy = x1 - x0, y1 - y0
        t = np.clip(((xs - x0) * dx + (ys - y0) * dy) / (dx * dx + dy * dy), 0.0, 1.0)
        best = np.minimum(best, np.hypot(xs - (x0 + t * dx), ys - (y0 + t * dy)))
    return best


def build():
    n = SIZE * SS
    ys, xs = np.mgrid[0:n, 0:n]
    xs, ys = (xs + 0.5) / SS, (ys + 0.5) / SS
    d = distance_to_polyline(xs, ys, POINTS)
    body = (d <= HALF).astype(np.float64)
    outer = (d <= HALF + OUTLINE).astype(np.float64)
    # Body: soft top-to-bottom shading (white -> light grey), so the tint keeps some form.
    shade = 1.0 - 0.14 * np.clip((ys - 12.0) / 40.0, 0.0, 1.0)
    rgb = body[..., None] * shade[..., None] + (1.0 - body[..., None]) * OUTLINE_RGB
    premult = (rgb * outer[..., None]).reshape(SIZE, SS, SIZE, SS, 3).mean(axis=(1, 3))
    cover = outer.reshape(SIZE, SS, SIZE, SS).mean(axis=(1, 3))
    straight = np.where(cover[..., None] > 1e-6, premult / np.maximum(cover, 1e-6)[..., None], OUTLINE_RGB)
    return np.clip(np.dstack([straight, cover]), 0.0, 1.0)


def write_tga(name, rgba):
    h, w = rgba.shape[:2]
    data = (rgba * 255 + 0.5).astype(np.uint8)
    bgra = data[..., [2, 1, 0, 3]]
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8 | 0x20)
    with open(os.path.join(ASSETS, name), "wb") as fh:
        fh.write(header)
        fh.write(bgra.tobytes())


if __name__ == "__main__":
    write_tga("Arrow.tga", build())
    print("wrote Assets/Arrow.tga")
