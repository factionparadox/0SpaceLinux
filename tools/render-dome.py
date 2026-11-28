#!/usr/bin/env python3
"""Render the 0-Space background: inside an Andalite Dome ship, at night.

Under the dome, the meadow the Andalites carry with them across space:
rolling hills fading into haze, a stream holding the light, tall tiered
trees in silhouette and grass underfoot. Overhead and round the sides, the
dome's glass ribs in true perspective, with deep space beyond in Andalite
blues, violet and teal. All of it a little out of focus, as if the eye is on
the windows in front. The middle stays dark and calm for the carousel; the
corners for the pills.

Everything is soft on purpose, to sit with the frosted glass and glow of the
shell instead of against it. Rendered offline at full size, with dithering so
the gradients never band.

    python3 tools/render-dome.py [out.png] [width] [height]

Colours come from lib/palette.nix when ZEROSPACE_PALETTE names its JSON (the
ship's build does this); otherwise the defaults below, which match it.
"""

import json
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = sys.argv[1] if len(sys.argv) > 1 else "art/dome.png"
W = int(sys.argv[2]) if len(sys.argv) > 2 else 2880
H = int(sys.argv[3]) if len(sys.argv) > 3 else 1920
S = H / 1920                      # sizes below are given at 1920 high
rng = np.random.default_rng(1996)

yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
u, v = xx / W, yy / H
HZ = 0.62                         # horizon (the ring floor), as a fraction of height


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def field(cx, cy, rx, ry):
    """A broad soft gaussian field, centred in fractions of the screen."""
    return np.exp(-(((u - cx) / rx) ** 2 + ((v - cy) / ry) ** 2))


def screen(img, colour, amount):
    """Light added the way light adds: never past white."""
    c = colour[None, None, :] * amount[..., None]
    return 1 - (1 - img) * (1 - c)


PALETTE = json.load(open(os.environ["ZEROSPACE_PALETTE"])) if os.environ.get("ZEROSPACE_PALETTE") else {}


def pal(name, default):
    return hexc(PALETTE.get(name, default))


FUR = pal("fur", "6aa2d8")       # Andalite fur blue, the shell's accent
TEAL = pal("teal", "2a9d9a")
VIOLET = pal("violet", "5a3fa8")
ICE = pal("ice", "cfe8ff")

# --- the sky: deep at the top, lifting towards the horizon, dark below -------------
top, mid, hz, low = hexc("#02040b"), hexc("#06102a"), hexc("#103456"), hexc("#030812")
img = np.empty((H, W, 3), np.float32)
a = smoothstep(0.0, HZ, v)[..., None]
img[:] = top * (1 - a) + mid * a
img += (hz - mid) * np.exp(-((v - HZ) / 0.07) ** 2)[..., None]
below = smoothstep(HZ, 1.0, v)[..., None]
img = img * (1 - below) + low * below

# --- broad colour, like light through thick glass -----------------------------------
img = screen(img, VIOLET, 0.48 * field(0.86, 0.14, 0.40, 0.32))
img = screen(img, TEAL, 0.30 * field(0.08, 0.70, 0.34, 0.28))
img = screen(img, FUR, 0.20 * field(0.50, 0.30, 0.55, 0.22))
img = screen(img, FUR, 0.10 * field(0.18, 0.18, 0.25, 0.20))
# Keep the middle, behind the front window, quiet.
calm = field(0.5, HZ - 0.03, 0.26, 0.24)
img *= (1 - 0.28 * calm)[..., None]

# --- stars: sparse, small, mostly overhead, fewer where the windows stand ------------
stars = np.zeros((H, W), np.float32)
n = int(2600 * (W * H) / (2880 * 1920))
sx = rng.uniform(0, W, n)
sy = H * HZ * rng.uniform(0, 1, n) ** 1.6
keep = rng.uniform(0, 1, n) > 0.75 * field(0.5, HZ - 0.03, 0.26, 0.24)[sy.astype(int), sx.astype(int)]
sx, sy = sx[keep], sy[keep]
mag = rng.uniform(0, 1, len(sx)) ** 3
np.add.at(stars, (sy.astype(int), sx.astype(int)), 0.25 + 0.75 * mag)
stars = gaussian_filter(stars, 0.7 * S) * 3.0
stars *= (1 - smoothstep(HZ - 0.12, HZ, v))
img = screen(img, ICE, np.clip(stars, 0, 1))

# --- bokeh: out-of-focus lights, the dome's own lamps far away ----------------------
bok = np.zeros((H, W, 3), np.float32)
for _ in range(34):
    # Weighted out to the sides and up into the corners.
    side = rng.choice([-1, 1])
    cx = 0.5 + side * (0.18 + 0.32 * rng.uniform(0, 1) ** 0.7)
    cy = rng.uniform(0.04, HZ + 0.06)
    r = (18 + 120 * rng.uniform(0, 1) ** 2.2) * S
    col = [FUR, TEAL, VIOLET, ICE][rng.choice(4, p=[0.42, 0.26, 0.20, 0.12])]
    px, py = cx * W, cy * H
    x0, x1 = int(max(0, px - r - 4)), int(min(W, px + r + 4))
    y0, y1 = int(max(0, py - r - 4)), int(min(H, py + r + 4))
    if x1 <= x0 or y1 <= y0:
        continue
    d = np.hypot(xx[y0:y1, x0:x1] - px, yy[y0:y1, x0:x1] - py) / r
    disc = smoothstep(1.0, 0.92, d) * (0.55 + 0.45 * smoothstep(0.55, 0.98, d))  # brighter rim
    amt = (0.05 + 0.13 * rng.uniform(0, 1) ** 2) * disc
    bok[y0:y1, x0:x1] += col * amt[..., None]
bok = gaussian_filter(bok, (1.6 * S, 1.6 * S, 0))
img = 1 - (1 - img) * (1 - np.clip(bok, 0, 1))


# --- the dome: glass ribs overhead, in true perspective -------------------------------
# A camera at the Dome's floor, tipped up so the horizon sits at HZ. Ribs are
# meridians and rings of a sphere round it.
FOV_Y = math.radians(100)
f = (H / 2) / math.tan(FOV_Y / 2)
pitch = math.atan((HZ - 0.5) * H / f)


def project(az, el):
    x = np.cos(el) * np.sin(az)
    y = np.sin(el)
    z = np.cos(el) * np.cos(az)
    # tip the camera up by `pitch`
    yc = y * math.cos(pitch) - z * math.sin(pitch)
    zc = y * math.sin(pitch) + z * math.cos(pitch)
    ok = zc > 0.05
    sx = W / 2 + f * x / np.where(ok, zc, 1)
    sy = H / 2 - f * yc / np.where(ok, zc, 1)
    return sx, sy, ok


lines = np.zeros((H, W), np.float32)


def draw(sx, sy, ok, weight):
    m = ok & (sx >= 0) & (sx < W - 1) & (sy >= 0) & (sy < H - 1)
    np.add.at(lines, (sy[m].astype(int), sx[m].astype(int)), weight[m] if np.ndim(weight) else weight)


t = np.linspace(0, 1, 9000)
for az in np.radians(np.arange(-75, 76, 18.75)):          # meridians
    el = np.radians(3 + 87 * t)
    sx, sy, ok = project(np.full_like(el, az), el)
    draw(sx, sy, ok, 0.03 + 0.07 * t)                     # brighter overhead
for deg in (34, 61):                              # rings
    az = np.radians(-85 + 170 * t)
    sx, sy, ok = project(az, np.full_like(az, math.radians(deg)))
    draw(sx, sy, ok, 0.035)
lines = gaussian_filter(lines, 0.9 * S) * 5.0
glow = gaussian_filter(lines, 14 * S) * 4.0
ribs = np.clip(lines * 0.9 + glow, 0, 1)
# Overhead they fade before the horizon; round the sides they come all the
# way down to the ground, where the dome meets the land.
side = smoothstep(0.22, 0.48, np.abs(u - 0.5))
ribs *= np.maximum(smoothstep(HZ - 0.10, HZ - 0.40, v), side * smoothstep(HZ + 0.01, HZ - 0.06, v))
ribs *= (1 - 0.55 * field(0.5, HZ - 0.03, 0.30, 0.26))    # and behind the windows
img = screen(img, FUR, 0.30 * ribs)
# glints where the light catches the glass
glint = field(0.80, 0.10, 0.10, 0.08) + 0.6 * field(0.22, 0.06, 0.08, 0.06)
img = screen(img, ICE, 0.5 * ribs * glint)

# --- the land the dome carries: a meadow of the home world --------------------------
# Layers of rolling hills, hazier with distance; a stream holding the light;
# tiered Andalite trees as dark silhouettes at the sides; grass in the
# foreground. Kept soft, as if the eye is focused on the windows in front.
from PIL import ImageDraw


def ridge(base, amp, seed, freq, rough=0.45):
    """A rolling hill line across the screen: y (fraction) for each column."""
    r = np.random.default_rng(seed)
    x = np.linspace(0, 1, W)
    y = np.zeros(W)
    a, f = 1.0, freq
    for _ in range(5):
        ph = r.uniform(0, 2 * np.pi)
        y += a * np.sin(2 * np.pi * f * x + ph)
        a *= rough
        f *= 2.1
    return base - amp * (y - y.min()) / (y.max() - y.min() + 1e-6)


def hills(img, line, col_top, col_bottom, soft):
    edge = smoothstep(-soft, soft, (v - line[None, :]) * H)
    depth = np.clip((v - line[None, :]) / 0.25, 0, 1)
    col = col_top[None, None, :] * (1 - depth[..., None]) + col_bottom[None, None, :] * depth[..., None]
    # a faint rim of light along the crest, from the dome's glow
    rim = np.exp(-(((v - line[None, :]) * H) / (2.2 * S)) ** 2) * 0.09
    out = img * (1 - edge[..., None]) + col * edge[..., None]
    return screen(out, FUR, rim)


# the glow of the far horizon, behind the hills
img = screen(img, FUR, 0.16 * np.exp(-((v - HZ + 0.01) / 0.035) ** 2) * field(0.5, HZ, 0.6, 1.0))
img = hills(img, ridge(HZ + 0.004, 0.035, 11, 1.3), hexc("#163a5e"), hexc("#0d2440"), 3.0 * S)
img = hills(img, ridge(HZ + 0.030, 0.045, 12, 0.9), hexc("#0f2e45"), hexc("#0a1d2e"), 2.0 * S)

# A still lake in the middle distance, holding the glow of the horizon and
# the dome's light; the near meadow rises in front of it.
lake_top = HZ + 0.034
water = smoothstep(lake_top - 0.001, lake_top + 0.002, v)
streaks = np.clip(gaussian_filter(rng.uniform(0, 1, (H, W)).astype(np.float32), (0.8 * S, 30 * S)) * 7 - 3.0, 0, 1)
depth_w = np.clip((v - lake_top) / 0.06, 0, 1)
wcol = (hexc("#1f4f78") * (1 - depth_w[..., None]) + hexc("#0b2540") * depth_w[..., None])
wcol = wcol * (0.85 + 0.25 * field(0.5, lake_top, 0.45, 1.0))[..., None]
img = img * (1 - water[..., None]) + wcol * water[..., None]
img = screen(img, ICE, 0.10 * water * streaks * (1 - depth_w))
img = screen(img, FUR, 0.25 * np.exp(-((v - lake_top) / 0.0025) ** 2) * field(0.5, HZ, 0.5, 1.0))  # the far shore's glint
img = hills(img, ridge(HZ + 0.105, 0.035, 13, 0.7), hexc("#0b2433"), hexc("#071723"), 1.6 * S)

# --- Andalite trees: tall, slender, with tiered canopies --------------------------
def tree(draw, x, base, height, col, rim, seed):
    r = np.random.default_rng(seed)
    bend = (r.uniform() - 0.5) * 0.10 * height
    top = base - height
    # trunk: slim, slightly curved, tapering
    pts_l, pts_r = [], []
    for k in np.linspace(0, 1, 24):
        cx = x + bend * k * k
        half = (0.018 * height) * (1 - 0.7 * k) + 1.2 * S
        y = base - k * height * 0.92
        pts_l.append((cx - half, y))
        pts_r.append((cx + half, y))
    draw.polygon(pts_l + pts_r[::-1], fill=col)
    # canopy: a few drooping tiers, each a loose cluster of leaf-masses, so
    # the edges are soft and broken rather than clean discs
    tiers = int(r.integers(3, 5))
    for j in range(tiers):
        k = 0.60 + 0.40 * j / max(1, tiers - 1)
        cx = x + bend * k * k
        cy = base - k * height * 0.95
        half = height * (0.17 - 0.07 * j / max(1, tiers - 1)) * r.uniform(0.85, 1.1)
        th = height * 0.022
        for _ in range(int(14 + 10 * half / height * 10)):
            t = r.uniform(-1, 1)
            px = cx + t * half
            py = cy + (t * t) * th * 1.6 + r.normal(0, th * 0.5)        # tips droop
            rx = height * r.uniform(0.018, 0.034) * (1.2 - 0.5 * abs(t))
            ry = rx * r.uniform(0.45, 0.7)
            draw.ellipse((px - rx, py - ry, px + rx, py + ry), fill=col)


def grove(specs, blur, col, rim):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for i, (fx, fb, fh) in enumerate(specs):
        tree(d, fx * W, fb * H, fh * H, col, rim, 400 + i + int(fh * 1000))
    arr = np.asarray(layer).astype(np.float32) / 255
    rgb, a = arr[..., :3], arr[..., 3]
    rgb = gaussian_filter(rgb * a[..., None], (blur, blur, 0))
    a = gaussian_filter(a, blur)
    return rgb, a


def put(img, rgb_a):
    rgb, a = rgb_a
    return img * (1 - a[..., None]) + rgb


# far trees, small and hazy, along the ridges at the sides
far = [(0.06, HZ + 0.03, 0.10), (0.11, HZ + 0.028, 0.13), (0.15, HZ + 0.035, 0.08),
       (0.84, HZ + 0.03, 0.11), (0.89, HZ + 0.025, 0.14), (0.95, HZ + 0.035, 0.09)]
img = put(img, grove(far, 2.2 * S, (20, 50, 78, 255), (70, 120, 170, 255)))
# near trees, tall and dark, framing the screen
near = [(0.035, 0.98, 0.62), (0.13, 1.02, 0.50), (0.90, 1.0, 0.58), (0.975, 0.97, 0.66)]
img = put(img, grove(near, 3.2 * S, (6, 16, 28, 255), (60, 110, 160, 255)))

# --- grass: the near meadow, dark, with fine blades catching the light --------------
gl = np.zeros((H, W), np.float32)
nb = int(9000 * W / 2880)
bx = rng.uniform(0, W, nb)
by = H * (1.0 - 0.20 * rng.uniform(0, 1, nb) ** 1.8)
blen = (6 + 44 * np.clip((by / H - 0.80) / 0.20, 0, 1) ** 1.5) * S
for x0, y0, L in zip(bx, by, blen):
    k = np.linspace(0, 1, 12)
    px = (x0 + (rng.uniform() - 0.5) * 0.4 * L * k * k).astype(int)
    py = (y0 - L * k).astype(int)
    m = (px >= 0) & (px < W) & (py >= 0) & (py < H)
    np.add.at(gl, (py[m], px[m]), 0.10 + 0.25 * k[m])
gl = gaussian_filter(gl, 1.4 * S)
img = img * (1 - 0.55 * np.clip(gl * 2, 0, 1))[..., None]        # dark blades
img = screen(img, TEAL, np.clip(gl * 0.7, 0, 0.35))                   # their lit tips

# motes of light drifting over the meadow
mo = np.zeros((H, W), np.float32)
for _ in range(int(70 * W / 2880)):
    mx, my = rng.uniform(0, W), H * rng.uniform(HZ + 0.04, 0.97)
    if abs(mx / W - 0.5) < 0.2 and my / H < 0.85:
        continue
    if 0 <= int(my) < H and 0 <= int(mx) < W:
        mo[int(my), int(mx)] += rng.uniform(0.6, 1.0)
mo = gaussian_filter(mo, 2.5 * S) * 60 * S * S
img = screen(img, hexc("#a8e8d8"), np.clip(mo, 0, 0.8))

# --- the base of the dome: a thin line of light where glass meets ground -----------
line = np.exp(-((v - HZ) / (0.0018 * 1920 / H)) ** 2) * (0.15 + 0.85 * side)
img = screen(img, FUR, 0.30 * line)

# --- finish: vignette and fine dither so gradients never band -------------------------
vig = 1 - 0.38 * smoothstep(0.35, 1.05, np.hypot((u - 0.5) * 1.15, (v - 0.48) * 1.3))
img *= vig[..., None]
img = np.clip(img, 0, 1) ** (1 / 1.05)
img = img * 255 + rng.uniform(-0.7, 0.7, img.shape)
Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(OUT, optimize=True)
print(OUT, f"{W}x{H}")
