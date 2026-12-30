#!/usr/bin/env python3
"""Generate assets/sky/apex_day.hdr and assets/sky/apex_night.hdr.

Both images are equirectangular Radiance HDR files stored as real RGBE data.
The day sky is a clear blue sky with layered procedural clouds. The night sky
is a deep blue star field with a faint Milky Way band. The game's sky shader
blends between them with the day-night cycle.
"""
import math
import os

W = 1024
H = 512


def smooth(t):
    return t * t * (3.0 - 2.0 * t)


def hash2(ix, iy, period):
    ix %= period
    n = (ix * 374761393 + iy * 668265263) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return (n & 0xFFFFFF) / float(0xFFFFFF)


def hash3(x, y, z):
    n = (int(x) * 374761393 + int(y) * 668265263 + int(z) * 2147483647) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return (n & 0xFFFFFF) / float(0xFFFFFF)


def pnoise(x, y, period):
    ix = int(math.floor(x))
    iy = int(math.floor(y))
    fx = smooth(x - ix)
    fy = smooth(y - iy)
    a = hash2(ix, iy, period)
    b = hash2(ix + 1, iy, period)
    c = hash2(ix, iy + 1, period)
    d = hash2(ix + 1, iy + 1, period)
    top = a + (b - a) * fx
    bot = c + (d - c) * fx
    return top + (bot - top) * fy


def fbm(x, y, period, octaves=4):
    total = 0.0
    amp = 0.5
    norm = 0.0
    p = period
    for _ in range(octaves):
        total += pnoise(x, y, p) * amp
        norm += amp
        x *= 2.0
        y *= 2.0
        p *= 2
        amp *= 0.5
    return total / norm


def mix(a, b, t):
    return a + (b - a) * t


def mix3(a, b, t):
    return (mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t))


def to_rgbe(rgb):
    r, g, b = rgb
    m = max(r, g, b)
    if m < 1e-32:
        return (0, 0, 0, 0)
    e = int(math.floor(math.log(m, 2.0))) + 1
    scale = 256.0 / (2.0 ** e)
    return (
        min(255, max(0, int(r * scale))),
        min(255, max(0, int(g * scale))),
        min(255, max(0, int(b * scale))),
        min(255, max(0, e + 128)),
    )


def write_hdr(out_path, rows):
    with open(out_path, "wb") as f:
        f.write(b"#?RADIANCE\n")
        f.write(b"FORMAT=32-bit_rle_rgbe\n\n")
        f.write(("-Y %d +X %d\n" % (H, W)).encode("ascii"))
        for row in rows:
            # New-style RLE scanline: 2, 2, width_hi, width_lo, then 4 channels.
            f.write(bytes((2, 2, (W >> 8) & 0xFF, W & 0xFF)))
            for c in range(4):
                vals = [px[c] for px in row]
                i = 0
                while i < W:
                    run_len = 1
                    while i + run_len < W and vals[i + run_len] == vals[i] and run_len < 127:
                        run_len += 1
                    if run_len >= 4:
                        f.write(bytes((128 + run_len, vals[i])))
                        i += run_len
                    else:
                        start = i
                        i += run_len
                        while i < W and (i - start) < 128:
                            # Stop a literal run before a long repeated run.
                            if i + 3 < W and vals[i] == vals[i + 1] == vals[i + 2] == vals[i + 3]:
                                break
                            i += 1
                        p = start
                        while p < i:
                            n = min(128, i - p)
                            f.write(bytes((n,)))
                            f.write(bytes(vals[p:p + n]))
                            p += n
    print("wrote", out_path, os.path.getsize(out_path), "bytes")


def build_day():
    # Linear-light colours (the sky shader uses the HDR texture as linear data).
    zenith = (0.055, 0.165, 0.470)
    mid_sky = (0.120, 0.330, 0.690)
    horizon = (0.520, 0.660, 0.840)
    ground = (0.030, 0.045, 0.070)
    cloud_shadow = (0.50, 0.58, 0.72)
    cloud_bright = (0.98, 1.04, 1.12)
    haze = (0.58, 0.68, 0.82)

    rows = []
    for y in range(H):
        v = (y + 0.5) / H
        elev = math.cos(v * math.pi)  # 1 at zenith, 0 at horizon, -1 at nadir
        row = []
        for x in range(W):
            u = (x + 0.5) / W
            az = u * 2.0 * math.pi - math.pi
            sin_t = math.sin(v * math.pi)
            # Direction on the unit sphere (matches the sky shader UV mapping).
            dx = sin_t * math.sin(az)
            dz = -sin_t * math.cos(az)
            dy = elev

            if dy >= 0.0:
                t = dy ** 0.55
                sky = mix3(horizon, mid_sky, min(1.0, t * 1.35))
                sky = mix3(sky, zenith, max(0.0, (t - 0.55) / 0.45))
                # Clouds: domain-warped periodic noise over the equirect map,
                # so shapes are broken up instead of reading as round blobs.
                cu = u * 26.0
                cv = (0.5 - v) * 17.0 + 1.3
                w1 = fbm(cu * 0.5 + 3.1, cv * 0.5 + 7.7, 13, 3) - 0.5
                w2 = fbm(cu * 0.5 + 9.4, cv * 0.5 + 2.2, 13, 3) - 0.5
                n = fbm(cu + w1 * 2.4, cv + w2 * 2.0, 26, 5)
                fine = fbm(cu * 2.7 + 11.0 + w2 * 4.0, cv * 2.7 + 5.0 + w1 * 4.0, 64, 3)
                dens = n * 0.76 + fine * 0.24
                # Cloud band sits above the horizon; fade into haze at the rim.
                mask = smooth(min(1.0, max(0.0, (dens - 0.555) / 0.145)))
                band = smooth(min(1.0, max(0.0, (dy - 0.03) / 0.26)))
                band *= 1.0 - 0.25 * smooth(min(1.0, max(0.0, (dy - 0.86) / 0.14)))
                cover = mask * band
                lit = smooth(min(1.0, max(0.0, (dens - 0.61) / 0.20)))
                ccol = mix3(cloud_shadow, cloud_bright, lit)
                # Warm tint on sun-facing cloud edges (sun sits toward +X).
                warm = max(0.0, dx) * 0.30 * lit
                ccol = (ccol[0] + warm * 0.32, ccol[1] + warm * 0.20, ccol[2] + warm * 0.07)
                col = mix3(sky, ccol, cover * 0.90)
                # Soft horizon haze so distant clouds melt into the sky line.
                hz = max(0.0, 1.0 - dy / 0.14)
                col = mix3(col, haze, hz * 0.42)
            else:
                col = mix3(horizon, ground, min(1.0, -dy * 3.0))
                # Reflected horizon glow just below the water line.
                band = max(0.0, 1.0 + dy * 6.0)
                col = mix3(col, (horizon[0] * 0.55, horizon[1] * 0.55, horizon[2] * 0.55), band * 0.5)
            row.append(to_rgbe(col))
        rows.append(row)
    return rows


def build_night():
    zenith = (0.004, 0.008, 0.028)
    horizon = (0.018, 0.032, 0.075)
    ground = (0.003, 0.004, 0.010)
    glow = (0.050, 0.045, 0.085)
    star_dim = (0.55, 0.62, 0.85)
    star_bright = (0.95, 0.97, 1.05)
    galaxy = (0.075, 0.090, 0.150)
    # Milky Way band axis (a tilted great circle).
    bx, by, bz = 0.42, 0.55, -0.72
    bl = math.sqrt(bx * bx + by * by + bz * bz)
    bx, by, bz = bx / bl, by / bl, bz / bl

    rows = []
    for y in range(H):
        v = (y + 0.5) / H
        elev = math.cos(v * math.pi)
        row = []
        for x in range(W):
            u = (x + 0.5) / W
            az = u * 2.0 * math.pi - math.pi
            sin_t = math.sin(v * math.pi)
            dx = sin_t * math.sin(az)
            dz = -sin_t * math.cos(az)
            dy = elev

            if dy >= 0.0:
                t = dy ** 0.6
                col = mix3(horizon, zenith, min(1.0, t * 1.25))
                # Faint airglow / city glow near the horizon.
                hz = max(0.0, 1.0 - dy / 0.20)
                col = mix3(col, glow, hz * hz * 0.55)

                # Milky Way: soft band with clumpy noise, brighter near the core.
                band = abs(dx * bx + dy * by + dz * bz)
                band_mask = max(0.0, 1.0 - band / 0.24)
                if band_mask > 0.0:
                    n1 = fbm(u * 22.0 + 2.3, (0.5 - v) * 14.0 + 1.7, 16, 4)
                    n2 = fbm(u * 54.0 + 7.1, (0.5 - v) * 30.0 + 3.2, 32, 3)
                    dust = smooth(min(1.0, max(0.0, (n1 * 0.65 + n2 * 0.35 - 0.34) / 0.38)))
                    core = max(0.0, 1.0 - abs(u - 0.58) / 0.20)
                    gm = band_mask * band_mask * (0.35 + 0.65 * dust) * (0.65 + 0.55 * core)
                    col = (col[0] + galaxy[0] * gm, col[1] + galaxy[1] * gm, col[2] + galaxy[2] * gm)

                # Stars: hashed angular cells, small crisp points, brighter along the band.
                for layer in range(2):
                    scale = 260.0 if layer == 0 else 150.0
                    cellx = int(math.floor(dx * scale))
                    celly = int(math.floor(dy * scale))
                    cellz = int(math.floor(dz * scale))
                    h = hash3(cellx * 3 + layer * 71, celly * 5 + layer * 29, cellz * 7 + layer * 13)
                    thr = 0.9962 if layer == 0 else 0.9978
                    if h > thr:
                        strength = (h - thr) / (1.0 - thr)
                        # Sub-cell position so stars do not sit on a coarse grid.
                        fx = dx * scale - math.floor(dx * scale)
                        fy = dy * scale - math.floor(dy * scale)
                        fz = dz * scale - math.floor(dz * scale)
                        px = abs(fx - 0.5) + abs(fy - 0.5) + abs(fz - 0.5)
                        pt = max(0.0, 1.0 - px * 1.7)
                        if pt > 0.0:
                            b = (0.35 + 0.65 * strength) * pt * (0.75 + 0.75 * band_mask)
                            sc = mix3(star_dim, star_bright, strength)
                            col = (col[0] + sc[0] * b * 1.3, col[1] + sc[1] * b * 1.3, col[2] + sc[2] * b * 1.3)
                col = mix3(col, (horizon[0] * 0.7, horizon[1] * 0.7, horizon[2] * 0.75), max(0.0, 1.0 - dy / 0.05) * 0.5)
            else:
                col = mix3(horizon, ground, min(1.0, -dy * 3.5))
            row.append(to_rgbe(col))
        rows.append(row)
    return rows


def main():
    out_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sky")
    os.makedirs(out_dir, exist_ok=True)
    write_hdr(os.path.join(out_dir, "apex_day.hdr"), build_day())
    write_hdr(os.path.join(out_dir, "apex_night.hdr"), build_night())


if __name__ == "__main__":
    main()
