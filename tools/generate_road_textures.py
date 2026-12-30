#!/usr/bin/env python3
"""Generate calibrated dark-aggregate road PBR maps and crisp marking decals.

Outputs (under textures/world/roads/):
  asphalt_aggregate.png    tileable aggregate luminance detail (mid-grey)
  asphalt_aggregate_n.png  tileable high-frequency micro-normal map
  markings/*.png           white RGBA masks with crisp anti-aliased edges
"""
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
ROADS = ROOT / "textures" / "world" / "roads"
MARK = ROADS / "markings"
MARK.mkdir(parents=True, exist_ok=True)

SIZE = 512
rng = np.random.default_rng(4127)


def periodic_noise(cells: int, seed: int) -> np.ndarray:
    """Tileable value noise."""
    r = np.random.default_rng(seed)
    grid = r.random((cells, cells)).astype(np.float32)
    ys = np.linspace(0, cells, SIZE, endpoint=False)
    xs = np.linspace(0, cells, SIZE, endpoint=False)
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = (ys - y0)[:, None]
    fx = (xs - x0)[None, :]
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % cells
    x1 = (x0 + 1) % cells
    a = grid[np.ix_(y0, x0)]
    b = grid[np.ix_(y0, x1)]
    c = grid[np.ix_(y1, x0)]
    d = grid[np.ix_(y1, x1)]
    top = a * (1 - fx) + b * fx
    bot = c * (1 - fx) + d * fx
    return top * (1 - fy) + bot * fy


# --- aggregate height / luminance -------------------------------------------
h = np.zeros((SIZE, SIZE), np.float32)
for cells, amp, seed in [(4, 0.18, 11), (8, 0.16, 23), (16, 0.15, 37), (32, 0.14, 51), (64, 0.12, 67)]:
    h += periodic_noise(cells, seed) * amp
h -= h.mean()

stones = np.zeros((SIZE, SIZE), np.float32)
for _ in range(2600):
    cx, cy = rng.integers(0, SIZE, 2)
    rad = int(rng.integers(1, 4))
    val = float(rng.normal(0.0, 0.16))
    for dy in range(-rad, rad + 1):
        for dx in range(-rad, rad + 1):
            if dx * dx + dy * dy <= rad * rad:
                stones[(cy + dy) % SIZE, (cx + dx) % SIZE] += val

lum = 0.52 + h * 0.9 + stones
ridge = np.abs(periodic_noise(9, 91) - 0.5)
crack = 1.0 - np.clip(ridge / 0.02, 0.0, 1.0)
lum -= crack * 0.10
lum = np.clip(lum, 0.24, 0.86)

rgb = np.stack([lum * 0.96, lum * 0.985, lum * 1.03], -1)  # slightly cool aggregate
Image.fromarray(np.clip(rgb * 255.0, 0, 255).astype(np.uint8), "RGB").save(
    ROADS / "asphalt_aggregate.png", optimize=True)

# --- micro normal map (wrap-safe) -------------------------------------------
height = np.pad(lum, 1, mode="wrap")
gx = (height[:-2, 2:] + 2 * height[1:-1, 2:] + height[2:, 2:]) - (
    height[:-2, :-2] + 2 * height[1:-1, :-2] + height[2:, :-2])
gy = (height[2:, :-2] + 2 * height[2:, 1:-1] + height[2:, 2:]) - (
    height[:-2, :-2] + 2 * height[:-2, 1:-1] + height[:-2, 2:])
strength = 2.6
nx = -gx * strength
ny = gy * strength
nz = np.ones_like(nx)
ln = np.sqrt(nx * nx + ny * ny + nz * nz)
nrm = np.stack([(nx / ln * 0.5 + 0.5) * 255, (ny / ln * 0.5 + 0.5) * 255, (nz / ln * 0.5 + 0.5) * 255], -1)
Image.fromarray(np.clip(nrm, 0, 255).astype(np.uint8), "RGB").save(
    ROADS / "asphalt_aggregate_n.png", optimize=True)


# --- crisp marking masks ----------------------------------------------------
SS = 4


def mask_image(w: int, h: int, draw_fn) -> Image.Image:
    im = Image.new("L", (w * SS, h * SS), 0)
    d = ImageDraw.Draw(im)
    draw_fn(d, w * SS, h * SS)
    im = im.resize((w, h), Image.LANCZOS)
    out = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    out.putalpha(im)
    return out


def s(v: float) -> int:
    return int(round(v * SS))


def draw_crosswalk(d, w, h):
    # 8 crisp zebra bars across the 12 m wide quad, full length along the road.
    period = w / 8.0
    for i in range(8):
        x0 = i * period + period * 0.24
        x1 = i * period + period * 0.76
        d.rectangle([s(x0 / SS), s(6), s(x1 / SS), s(h / SS - 6)], fill=255)


def draw_stop_line(d, w, h):
    d.rectangle([s(4), s(8), s(w / SS - 4), s(h / SS - 8)], fill=255)


def draw_double_yellow(d, w, h):
    d.rectangle([s(12), s(2), s(25), s(h / SS - 2)], fill=255)
    d.rectangle([s(39), s(2), s(52), s(h / SS - 2)], fill=255)


def draw_lane_dash(d, w, h):
    d.rounded_rectangle([s(20), s(14), s(44), s(h / SS - 14)], radius=s(5), fill=255)


def draw_lane_solid(d, w, h):
    d.rectangle([s(20), s(2), s(44), s(h / SS - 2)], fill=255)


def draw_arrow_straight_right(d, w, h):
    W, H = w / SS, h / SS
    # Straight stem and head.
    d.rectangle([s(W * 0.33), s(H * 0.44), s(W * 0.51), s(H * 0.92)], fill=255)
    d.polygon([(s(W * 0.42), s(H * 0.10)), (s(W * 0.20), s(H * 0.46)), (s(W * 0.64), s(H * 0.46))], fill=255)
    # Right-turn branch and head.
    d.rectangle([s(W * 0.49), s(H * 0.56), s(W * 0.78), s(H * 0.66)], fill=255)
    d.polygon([(s(W * 0.96), s(H * 0.61)), (s(W * 0.74), s(H * 0.44)), (s(W * 0.74), s(H * 0.78))], fill=255)


def draw_arrow_right(d, w, h):
    W, H = w / SS, h / SS
    d.rectangle([s(W * 0.10), s(H * 0.40), s(W * 0.62), s(H * 0.60)], fill=255)
    d.polygon([(s(W * 0.94), s(H * 0.50)), (s(W * 0.58), s(H * 0.16)), (s(W * 0.58), s(H * 0.84))], fill=255)


MARK_SPECS = [
    ("crosswalk.png", 256, 96, draw_crosswalk),
    ("stop_line.png", 256, 48, draw_stop_line),
    ("yellow_double_line.png", 64, 256, draw_double_yellow),
    ("lane_dash.png", 64, 256, draw_lane_dash),
    ("lane_solid.png", 64, 256, draw_lane_solid),
    ("arrow_straight_right.png", 128, 256, draw_arrow_straight_right),
    ("arrow_right.png", 128, 128, draw_arrow_right),
]
for name, w, h, fn in MARK_SPECS:
    mask_image(w, h, fn).save(MARK / name, optimize=True)

print("road textures written:", len(list(ROADS.glob("*.png"))) + len(list(MARK.glob("*.png"))), "PNG files")
