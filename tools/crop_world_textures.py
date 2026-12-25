#!/usr/bin/env python3
"""Crop the world texture sheets into single-tile PNGs with PBR maps.

Source sheets (reference only, never imported by Godot):
  S1 = building textures.webp       (6-tile rows)
  S2 = map and building textures.webp (labelled sheet)

Every output tile is its own file under textures/world/. Each albedo crop gets
a matching normal map (_n) and roughness map (_r). Glass crops also get an
emission mask (_e). Road marking crops are RGBA decals.
"""
from pathlib import Path
from PIL import Image
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
ATT = ROOT / ".cloud-attachments"
OUT = ROOT / "textures" / "world"
S1 = ATT / "1c522e2586c4e820419602cf88597a4c88b4e2abfe895f60673eaa6bbc37817d.webp"
S2 = ATT / "328da5c8bb54b3fbe722d07656a8709016978ddcbb93ac1eed013c606da7cd99.webp"

s1 = Image.open(S1).convert("RGB")
s2 = Image.open(S2).convert("RGB")


def sub(folder: str, name: str) -> Path:
    d = OUT / folder
    d.mkdir(parents=True, exist_ok=True)
    return d / name


def crop(sheet: Image.Image, rect, alpha: bool = False) -> Image.Image:
    x0, y0, x1, y1 = rect
    im = sheet.crop((x0, y0, x1 + 1, y1 + 1))
    return im.convert("RGBA") if alpha else im


def seamless(arr: np.ndarray, edge: int = 8) -> np.ndarray:
    """Cross-fade the border with wrapped content so repeats do not seam."""
    a = arr.astype(np.float32)
    h, w = a.shape[:2]
    edge = max(2, min(edge, h // 6, w // 6))
    out = a.copy()
    for i in range(edge):
        t = (i + 1.0) / (edge + 1.0)
        out[i] = a[i] * (1 - t) + a[h - edge + i] * t
        out[h - 1 - i] = a[h - 1 - i] * (1 - t) + a[edge - 1 - i] * t
        out[:, i] = out[:, i] * (1 - t) + out[:, w - edge + i] * t
        out[:, w - 1 - i] = out[:, w - 1 - i] * (1 - t) + out[:, edge - 1 - i] * t
    return np.clip(out, 0, 255).astype(np.uint8)


def plain_patch(img: Image.Image, rect, size: int = 56) -> Image.Image:
    """Pick the lowest-variance square patch in rect: a plain wall swatch."""
    x0, y0, x1, y1 = rect
    a = np.asarray(img.crop((x0, y0, x1 + 1, y1 + 1)).convert("L")).astype(np.float32)
    h, w = a.shape
    size = min(size, w - 2, h - 2)
    best = None
    best_var = 1e18
    for yy in range(0, h - size, 4):
        for xx in range(0, w - size, 4):
            patch = a[yy:yy + size, xx:xx + size]
            v = float(patch.std())
            if v < best_var:
                best_var = v
                best = (x0 + xx, y0 + yy, x0 + xx + size - 1, y0 + yy + size - 1)
    return img.crop((best[0], best[1], best[2] + 1, best[3] + 1))


def normal_map(rgb: np.ndarray, strength: float = 1.4) -> Image.Image:
    lum = (0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]) / 255.0
    lum = np.pad(lum, 1, mode="edge")
    gx = (lum[:-2, 2:] + 2 * lum[1:-1, 2:] + lum[2:, 2:]) - (lum[:-2, :-2] + 2 * lum[1:-1, :-2] + lum[2:, :-2])
    gy = (lum[2:, :-2] + 2 * lum[2:, 1:-1] + lum[2:, 2:]) - (lum[:-2, :-2] + 2 * lum[:-2, 1:-1] + lum[:-2, 2:])
    nx = -gx * strength
    ny = gy * strength
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / ln, ny / ln, nz / ln
    out = np.stack([(nx * 0.5 + 0.5) * 255, (ny * 0.5 + 0.5) * 255, (nz * 0.5 + 0.5) * 255], -1)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")


def roughness_map(rgb: np.ndarray, lo: float, hi: float, frame_hi: float | None = None) -> Image.Image:
    lum = (0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]) / 255.0
    # dark / saturated areas are smoother (glass, paint, wet stains) -> map lo..hi
    smooth = np.clip((lum - 0.18) / 0.62, 0, 1)
    r = lo + (hi - lo) * (1.0 - smooth * 0.65 - lum * 0.35 + 0.5)
    r = np.clip(r, lo, hi)
    if frame_hi is not None:
        sat = rgb.max(2) - rgb.min(2)
        frame = ((lum > 0.55) & (sat < 30)).astype(np.float32)
        r = r * (1 - frame) + frame_hi * frame
    return Image.fromarray((np.clip(r, 0, 1) * 255).astype(np.uint8), "L")


def emission_map(rgb: np.ndarray) -> Image.Image:
    r = rgb[..., 0].astype(np.float32)
    g = rgb[..., 1].astype(np.float32)
    b = rgb[..., 2].astype(np.float32)
    # warm bright windows only (electric lights), not the cool sky reflections
    warm = np.clip((r - b - 12) / 45.0, 0, 1) * np.clip((r - 115) / 80.0, 0, 1)
    out = np.stack([warm * 255, warm * 235, warm * 170], -1)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")


def key_markings(img: Image.Image, mode: str = "white") -> Image.Image:
    """Turn dark asphalt background into alpha for a road marking decal."""
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    if mode == "yellow":
        mask = np.clip((r - b - 35) / 55.0, 0, 1) * np.clip((lum - 80) / 60.0, 0, 1)
    else:
        mask = np.clip((lum - 105) / 55.0, 0, 1)
    alpha = np.clip(mask, 0, 1) * 255
    out = np.dstack([a, alpha]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def emit(folder: str, name: str, rgb_img: Image.Image, family: str, tile: bool = False,
         normal_strength: float = 1.2) -> None:
    if tile:
        arr = seamless(np.asarray(rgb_img))
    else:
        arr = np.asarray(rgb_img.convert("RGB")).copy()
    im = Image.fromarray(arr, "RGB")
    im.save(sub(folder, name + ".png"), optimize=True)

    n = normal_map(arr, normal_strength)
    if tile:
        n = Image.fromarray(seamless(np.asarray(n), 6), "RGB")
    n.save(sub(folder, name + "_n.png"), optimize=True)

    if family == "glass":
        rm = roughness_map(arr, 0.09, 0.15, frame_hi=0.32)
        em = emission_map(arr)
        if tile:
            em = Image.fromarray(seamless(np.asarray(em), 6), "RGB")
        em.save(sub(folder, name + "_e.png"), optimize=True)
    elif family == "concrete":
        rm = roughness_map(arr, 0.82, 0.92)
    elif family == "brick":
        rm = roughness_map(arr, 0.80, 0.90)
    elif family == "corrugated":
        rm = roughness_map(arr, 0.45, 0.60)
    elif family == "adobe":
        rm = roughness_map(arr, 0.85, 0.95)
    elif family == "trim":
        rm = roughness_map(arr, 0.55, 0.72)
    elif family == "terrain":
        rm = roughness_map(arr, 0.86, 0.96)
    elif family == "sidewalk":
        rm = roughness_map(arr, 0.78, 0.90)
    else:
        rm = roughness_map(arr, 0.86, 0.94)
    if tile:
        rm = Image.fromarray(seamless(np.asarray(rm.convert("RGB")), 6).mean(2).astype(np.uint8), "L")
    rm.save(sub(folder, name + "_r.png"), optimize=True)


def split_bands(img: Image.Image, top_frac: float, bot_frac: float):
    w, h = img.size
    top = img.crop((0, 0, w, int(h * top_frac)))
    bottom = img.crop((0, int(h * (1.0 - bot_frac)), w, h))
    return top, bottom


# ---------------------------------------------------------------- glass ---
for label, rect in [("a", (37, 67, 182, 264)), ("b", (190, 67, 334, 264))]:
    t = crop(s2, rect)
    up, lob = split_bands(t, 0.74, 0.24)
    emit("buildings/glass", f"glass_facade_{label}_upper", up, "glass", tile=False, normal_strength=1.0)
    emit("buildings/glass", f"glass_facade_{label}_lobby", lob, "glass", tile=False, normal_strength=1.0)

for i, (x0, x1) in enumerate([(38, 180), (199, 342), (360, 503), (520, 664), (681, 824), (842, 985)], 1):
    emit("buildings/glass", f"glass_{i:02d}", crop(s1, (x0, 37, x1, 189)), "glass", tile=True, normal_strength=0.9)

# ------------------------------------------------------------- concrete ---
for label, rect in [("a", (360, 67, 507, 264)), ("b", (516, 67, 660, 264))]:
    t = crop(s2, rect)
    up, ent = split_bands(t, 0.76, 0.24)
    emit("buildings/concrete", f"concrete_apt_{label}_upper", up, "concrete", tile=False)
    emit("buildings/concrete", f"concrete_apt_{label}_entry", ent, "concrete", tile=False)

for i, (x0, x1) in enumerate([(37, 182), (198, 342), (359, 503), (520, 664), (681, 825), (842, 986)], 1):
    emit("buildings/concrete", f"concrete_{i:02d}", crop(s1, (x0, 235, x1, 372)), "concrete", tile=True)

plain = plain_patch(s2, (360, 67, 507, 264), 64)
emit("buildings/concrete", "concrete_plain", plain, "concrete", tile=True, normal_strength=0.8)

# ---------------------------------------------------------------- brick ---
for label, rect in [("a", (688, 67, 833, 264)), ("b", (841, 67, 986, 264))]:
    t = crop(s2, rect)
    up, shop = split_bands(t, 0.60, 0.40)
    emit("buildings/brick", f"brick_com_{label}_upper", up, "brick", tile=False)
    emit("buildings/brick", f"brick_com_{label}_shop", shop, "brick", tile=False)

for i, (x0, x1) in enumerate([(37, 182), (198, 342), (359, 503), (520, 664), (681, 825), (842, 986)], 1):
    t = crop(s1, (x0, 409, x1, 553))
    up, shop = split_bands(t, 0.58, 0.42)
    emit("buildings/brick", f"brick_{i:02d}_upper", up, "brick", tile=True)
    emit("buildings/brick", f"brick_{i:02d}_shop", shop, "brick", tile=False)

plain = plain_patch(s2, (688, 67, 833, 264), 64)
emit("buildings/brick", "brick_plain", plain, "brick", tile=True, normal_strength=1.6)

# ----------------------------------------------------------- corrugated ---
for label, rects in [("a", ((37, 304, 182, 397), (190, 304, 334, 397))),
                     ("c", ((37, 405, 182, 499), (190, 405, 334, 499)))]:
    for k, rect in enumerate(rects):
        t = crop(s2, rect)
        up, door = split_bands(t, 0.48, 0.52)
        tag = f"{label}" if k == 0 else ("b" if label == "a" else "d")
        emit("buildings/corrugated", f"warehouse_{tag}_upper", up, "corrugated", tile=False)
        emit("buildings/corrugated", f"warehouse_{tag}_door", door, "corrugated", tile=False)

for i, (x0, x1) in enumerate([(37, 182), (198, 342), (359, 503), (520, 664), (681, 825), (842, 986)], 1):
    emit("buildings/corrugated", f"corrugated_{i:02d}", crop(s1, (x0, 590, x1, 732)), "corrugated", tile=True, normal_strength=1.9)

plain = plain_patch(s1, (37, 590, 182, 732), 64)
emit("buildings/corrugated", "corrugated_plain", plain, "corrugated", tile=True, normal_strength=1.9)

# ---------------------------------------------------------------- adobe ---
for tag, rect in [("a", (363, 304, 507, 397)), ("b", (516, 304, 660, 397)),
                  ("c", (363, 405, 507, 499)), ("d", (516, 405, 660, 499))]:
    t = crop(s2, rect)
    up, door = split_bands(t, 0.53, 0.45)
    emit("buildings/adobe", f"adobe_{tag}_upper", up, "adobe", tile=False)
    emit("buildings/adobe", f"adobe_{tag}_door", door, "adobe", tile=False)

for i, (x0, x1) in enumerate([(37, 182), (198, 342), (359, 503), (520, 664), (681, 825), (842, 986)], 1):
    emit("buildings/adobe", f"plaster_{i:02d}", crop(s1, (x0, 844, x1, 987)), "adobe", tile=True, normal_strength=1.5)

plain = plain_patch(s2, (363, 304, 507, 397), 64)
emit("buildings/adobe", "adobe_plain", plain, "adobe", tile=True, normal_strength=1.5)

# ------------------------------------------------- rooftop utilities kit ---
KIT = {
    "ac_unit": (696, 313, 744, 348),
    "ac_unit_b": (696, 355, 744, 390),
    "duct_curve": (745, 317, 789, 386),
    "roof_unit": (798, 312, 831, 347),
    "ac_unit_c": (843, 313, 892, 348),
    "meter_cabinet": (898, 313, 940, 366),
    "roof_louvre": (940, 313, 977, 353),
    "roof_vent_box": (801, 363, 833, 394),
    "air_handler": (845, 362, 898, 401),
    "pipe_run": (893, 360, 976, 396),
    "louvre_a": (698, 408, 745, 443),
    "louvre_b": (751, 408, 798, 443),
    "junction_box": (803, 408, 825, 443),
    "duct_straight": (831, 408, 940, 440),
    "duct_tee": (900, 433, 932, 462),
    "pipe_stack": (938, 406, 978, 494),
    "duct_elbow": (696, 451, 745, 492),
    "roof_hatch": (743, 451, 783, 492),
    "elevator_door": (788, 451, 834, 492),
    "roof_access_hatch": (845, 451, 884, 492),
    "pipe_pair": (888, 448, 978, 492),
}
for name, rect in KIT.items():
    emit("buildings/trim", name, crop(s2, rect), "trim", tile=False, normal_strength=1.2)

# ---------------------------------------------------------------- roads ---
emit("roads", "asphalt_highway", crop(s2, (37, 576, 256, 768)), "asphalt", tile=True, normal_strength=1.0)
emit("roads", "asphalt_runway", crop(s2, (46, 578, 96, 766)), "asphalt", tile=True, normal_strength=0.9)
emit("roads", "cracked_street", crop(s2, (281, 576, 499, 768)), "asphalt", tile=True, normal_strength=1.1)
emit("roads", "gravel_dirt", crop(s2, (767, 576, 986, 768)), "gravel", tile=True, normal_strength=1.6)
emit("roads", "sidewalk", crop(s2, (524, 576, 743, 665)), "sidewalk", tile=True, normal_strength=0.8)
emit("roads", "kerb_face", crop(s2, (524, 665, 743, 688)), "sidewalk", tile=True, normal_strength=0.8)

# markings: alpha decals, each from its own rect inside the markings box
mk = sub("roads/markings", "crosswalk.png")
key_markings(crop(s2, (773, 828, 912, 876))).save(mk, optimize=True)
key_markings(crop(s2, (832, 927, 872, 982))).save(sub("roads/markings", "arrow_straight_right.png"), optimize=True)
key_markings(crop(s2, (934, 908, 969, 932))).save(sub("roads/markings", "arrow_right.png"), optimize=True)
key_markings(crop(s2, (829, 894, 869, 904))).save(sub("roads/markings", "stop_line.png"), optimize=True)
key_markings(crop(s2, (816, 892, 826, 985)), "yellow").save(sub("roads/markings", "yellow_double_line.png"), optimize=True)
key_markings(crop(s2, (882, 884, 911, 924))).save(sub("roads/markings", "junction_patch.png"), optimize=True)

# -------------------------------------------------------------- terrain ---
emit("terrain", "desert_sand", crop(s2, (37, 807, 256, 999)), "terrain", tile=True, normal_strength=1.5)
emit("terrain", "grassy_plains", crop(s2, (281, 807, 499, 999)), "terrain", tile=True, normal_strength=1.3)
emit("terrain", "rocky_cliff", crop(s2, (524, 807, 743, 999)), "terrain", tile=True, normal_strength=2.2)

count = len(list(OUT.rglob("*.png")))
print(f"crops written: {count} PNG files under {OUT}")
