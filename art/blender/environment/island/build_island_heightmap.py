#!/usr/bin/env python3
"""Author the DROP island height field.

One file is the single source of truth for the level: `island_height.u16` (heights) plus
`island_layout.json` (route waypoints, pads, landmarks).  The Godot terrain builder, the
vegetation scatter and the level assembly all read these, so the mesh, the collision, the
planting and the parkour geometry cannot drift apart.

Run:  python3 art/blender/environment/island/build_island_heightmap.py
"""

from __future__ import annotations

import json
import os
import struct
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
GAME_DATA = os.path.join(ROOT, "game", "levels", "island", "data")

GRID = 640
EXTENT = 800.0
HMIN, HMAX = -10.0, 74.0
SEA_LEVEL = 1.15


def smoothstep(a: float, b: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise2(n: int, cells: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    t = np.arange(n) * cells / n
    i0 = np.floor(t).astype(int) % cells
    i1 = (i0 + 1) % cells
    f = t - np.floor(t)
    f = f * f * (3.0 - 2.0 * f)
    a = g[np.ix_(i0, i0)]
    b = g[np.ix_(i0, i1)]
    c = g[np.ix_(i1, i0)]
    d = g[np.ix_(i1, i1)]
    fx = f[None, :]
    fz = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fz) + (c * (1 - fx) + d * fx) * fz


def fbm(n: int, cells: int, seed: int, octaves: int = 5, persistence: float = 0.5) -> np.ndarray:
    total = np.zeros((n, n))
    amp = 1.0
    norm = 0.0
    c = cells
    for o in range(octaves):
        total += amp * noise2(n, c, seed + o * 977)
        norm += amp
        amp *= persistence
        c = min(c * 2, n)
    return total / norm


def ridged(n: int, cells: int, seed: int, octaves: int = 4) -> np.ndarray:
    total = np.zeros((n, n))
    amp = 1.0
    norm = 0.0
    c = cells
    for o in range(octaves):
        v = 1.0 - np.abs(noise2(n, c, seed + o * 613) * 2.0 - 1.0)
        total += amp * v * v
        norm += amp
        amp *= 0.5
        c = min(c * 2, n)
    return total / norm


def gauss(x: np.ndarray, z: np.ndarray, cx: float, cz: float, sx: float, sz: float, rot: float = 0.0) -> np.ndarray:
    dx = x - cx
    dz = z - cz
    if rot:
        c, s = np.cos(rot), np.sin(rot)
        dx, dz = c * dx + s * dz, -s * dx + c * dz
    return np.exp(-((dx / sx) ** 2 + (dz / sz) ** 2))


# --- layout -----------------------------------------------------------------------------------
# Coordinates: +X east, +Z south, metres.  The facility sits south-east on a raised pad, the
# drop landing zone is the north-west plateau, the route runs plateau -> ridges -> marsh bank ->
# rock shore -> facility ramp.
ROUTE = [
    # x, z, height, corridor half-width
    (-96.0, -208.0, 50.0, 26.0),
    (-82.0, -160.0, 46.0, 15.0),
    (-58.0, -104.0, 38.0, 11.0),
    (-70.0, -46.0, 30.0, 10.0),
    (-34.0, 10.0, 20.0, 12.0),
    (14.0, 44.0, 8.5, 12.0),
    (64.0, 48.0, 6.5, 10.0),
    (112.0, 62.0, 8.0, 11.0),
    (128.0, 100.0, 14.0, 10.0),
    (118.0, 138.0, 18.0, 18.0),
]

DROP_PLATEAU = {"center": [-96.0, -208.0], "height": 50.0, "radius": 34.0}
FACILITY_PAD = {"center": [118.0, 138.0], "half": [54.0, 36.0], "height": 18.0, "rot": 0.0}
EXTRACTION = {"center": [168.0, 40.0], "height": None}
MARSH = {"center": [0.0, 34.0], "half": [150.0, 70.0], "rot": -0.15, "depth": -3.0}


def route_distance(x: np.ndarray, z: np.ndarray):
    """Signed distance to the route polyline plus the interpolated route height and width."""
    dist = np.full(x.shape, 1e9)
    height = np.zeros(x.shape)
    width = np.zeros(x.shape)
    for a, b in zip(ROUTE, ROUTE[1:]):
        ax, az, ah, aw = a
        bx, bz, bh, bw = b
        ex, ez = bx - ax, bz - az
        seg = ex * ex + ez * ez
        t = np.clip(((x - ax) * ex + (z - az) * ez) / seg, 0.0, 1.0)
        px, pz = ax + ex * t, az + ez * t
        d = np.hypot(x - px, z - pz)
        closer = d < dist
        dist = np.where(closer, d, dist)
        height = np.where(closer, ah + (bh - ah) * t, height)
        width = np.where(closer, aw + (bw - aw) * t, width)
    return dist, height, width


def segment_distance(x: np.ndarray, z: np.ndarray, a, b):
    """Distance to segment a-b plus the 0..1 position along it."""
    ax, az = a
    bx, bz = b
    ex, ez = bx - ax, bz - az
    seg = ex * ex + ez * ez
    t = np.clip(((x - ax) * ex + (z - az) * ez) / seg, 0.0, 1.0)
    px, pz = ax + ex * t, az + ez * t
    return np.hypot(x - px, z - pz), t


# Ribs of rock that cross the traverse: crest lines the player weaves between for cover.
# (ax, az, bx, bz, amplitude, crest half-width)
RIBS = [
    (-24.0, -128.0, -150.0, -108.0, 9.0, 8.0),
    (-150.0, -78.0, -30.0, -62.0, 11.0, 9.0),
    (-18.0, -34.0, -128.0, -12.0, 8.5, 7.5),
    (-120.0, 18.0, -46.0, 34.0, 10.0, 8.0),
    (-30.0, 66.0, 96.0, 76.0, 7.0, 9.0),
    (140.0, 20.0, 214.0, 66.0, 12.0, 10.0),
    (60.0, -170.0, 168.0, -132.0, 14.0, 12.0),
    (150.0, -60.0, 214.0, -14.0, 9.0, 8.0),
]


def build() -> np.ndarray:
    xs = np.linspace(-EXTENT / 2, EXTENT / 2, GRID)
    X, Z = np.meshgrid(xs, xs)

    # Domain warp, so the coastline has headlands and inlets instead of a potato outline.
    wx = 58.0 * (fbm(GRID, 5, 1201, 3) - 0.5) + 20.0 * (fbm(GRID, 17, 1202, 3) - 0.5)
    wz = 58.0 * (fbm(GRID, 5, 2202, 3) - 0.5) + 20.0 * (fbm(GRID, 17, 2203, 3) - 0.5)
    WX, WZ = X + wx, Z + wz

    islands = [
        (1.15, -70.0, -170.0, 220.0, 205.0, 0.15),
        (0.95, 30.0, -20.0, 210.0, 160.0, -0.20),
        (0.90, 150.0, 130.0, 175.0, 155.0, 0.35),
        (0.70, -210.0, 40.0, 150.0, 160.0, -0.10),
        (0.62, -60.0, 180.0, 155.0, 135.0, 0.00),
        (0.45, 250.0, -60.0, 120.0, 120.0, 0.00),
        (0.34, 40.0, -300.0, 90.0, 60.0, 0.4),
        (0.30, -250.0, -110.0, 90.0, 55.0, -0.6),
        (0.28, 260.0, 190.0, 75.0, 55.0, 0.9),
        (0.24, -160.0, 230.0, 80.0, 45.0, 0.2),
        (0.22, 40.0, 275.0, 70.0, 40.0, -0.3),
    ]
    land = np.zeros((GRID, GRID))
    for amp, cx, cz, sx, sz, rot in islands:
        land += amp * gauss(WX, WZ, cx, cz, sx, sz, rot)
    land = land / 1.35 + 0.16 * (fbm(GRID, 7, 11, 4) - 0.5)

    coast = smoothstep(0.40, 0.62, land)
    inland = smoothstep(0.46, 0.80, land)

    # Base: a low shelf just above the water that climbs gently inland.
    h = -6.5 + coast * 7.0 + inland * 6.0

    # Beach band: a walkable shelf a couple of metres above the water along the whole coast.
    beach = smoothstep(0.22, 0.46, coast) * (1.0 - smoothstep(0.55, 0.80, coast))
    h = h * (1.0 - beach * 0.75) + (SEA_LEVEL + 1.2 + 2.6 * coast) * beach * 0.75

    # North-west drop plateau: a broad flat-top mesa the airship drops over.
    plat = gauss(X, Z, -96.0, -208.0, 138.0, 126.0, 0.18)
    h += (DROP_PLATEAU["height"] - 7.0) * smoothstep(0.30, 1.0, plat)

    # A second high shoulder to frame the descent and hide the north horizon.
    h += 30.0 * smoothstep(0.22, 1.0, gauss(X, Z, 132.0, -238.0, 150.0, 110.0, -0.3))

    # Rock ribs: authored crest lines that give cover and cut the sightlines.
    for ax, az, bx, bz, amp, w in RIBS:
        d, _ = segment_distance(X, Z, (ax, az), (bx, bz))
        crest = np.exp(-(d / w) ** 2) * amp
        shoulder = np.exp(-(d / (w * 3.4)) ** 2) * amp * 0.35
        h += crest + shoulder

    # Karst roughness across the interior, strongest away from the route.
    karst = ridged(GRID, 9, 51, 4) - 0.42
    h += 11.0 * karst * smoothstep(0.25, 0.75, inland)

    # Shelter the marsh basin: algae flats just above and below the water line.
    marsh = gauss(X, Z, MARSH["center"][0], MARSH["center"][1], 160.0, 78.0, MARSH["rot"])
    marsh_m = smoothstep(0.25, 0.95, marsh)
    h = h * (1.0 - 0.88 * marsh_m) + MARSH["depth"] * marsh_m

    # Route corridor: blend the ground to the authored profile so the traverse is walkable.
    # The blend is widened and narrowed by noise so it reads as a natural saddle, not a road.
    dist, route_h, route_w = route_distance(X, Z)
    wobble = 0.60 + 0.70 * fbm(GRID, 14, 4242, 3)
    corridor = (1.0 - smoothstep(route_w * 0.40 * wobble, route_w * 1.30 * wobble, dist)) ** 1.4
    h = h * (1.0 - corridor) + route_h * corridor

    # Facility pad: flat, with a hard concrete edge.
    pad = 1.0 - smoothstep(0.74, 1.0, np.maximum.reduce([
        np.abs(X - FACILITY_PAD["center"][0]) / FACILITY_PAD["half"][0],
        np.abs(Z - FACILITY_PAD["center"][1]) / FACILITY_PAD["half"][1],
    ]))
    h = h * (1.0 - pad) + FACILITY_PAD["height"] * pad

    # Extraction shore shelf.
    ex_x, ex_z = EXTRACTION["center"]
    shelf = 1.0 - smoothstep(0.55, 1.0, np.maximum.reduce([
        np.abs(X - ex_x) / 28.0, np.abs(Z - ex_z) / 24.0]))
    h = h * (1.0 - shelf) + 7.0 * shelf

    # Surface detail: broad undulation plus a little roughness, kept gentle on the route.
    h += (fbm(GRID, 22, 305, 4) - 0.5) * 6.0 * (1.0 - corridor * 0.9) * (0.35 + coast * 0.65)
    h += (fbm(GRID, 96, 991, 3) - 0.5) * 0.9 * (1.0 - corridor * 0.75)

    # Keep the sea floor flat and the shore crisp.
    h = np.where(h < SEA_LEVEL, np.maximum(h, -7.0), h)
    return np.clip(h, HMIN, HMAX)


def report_route_slopes(h: np.ndarray) -> None:
    xs = np.linspace(-EXTENT / 2, EXTENT / 2, GRID)
    cell = EXTENT / GRID
    worst = 0.0
    for a, b in zip(ROUTE, ROUTE[1:]):
        steps = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) / cell)
        prev = None
        for i in range(steps + 1):
            t = i / max(steps, 1)
            x = a[0] + (b[0] - a[0]) * t
            z = a[1] + (b[1] - a[1]) * t
            ix = int((x + EXTENT / 2) / cell)
            iz = int((z + EXTENT / 2) / cell)
            y = h[min(max(iz, 0), GRID - 1), min(max(ix, 0), GRID - 1)]
            if prev is not None:
                run = np.hypot(x - prev[0], z - prev[1])
                if run > 0.01:
                    worst = max(worst, abs(y - prev[1]) / run)
            prev = (x, y)
    print(f"route max slope {np.degrees(np.arctan(worst)):.1f} deg")


def write_png(path: str, img: np.ndarray) -> None:
    img = np.asarray(img, dtype=np.uint8)
    h, w = img.shape[:2]
    if img.ndim == 3:
        raw = b"".join(b"\x00" + img[y].astype(np.uint8).tobytes() for y in range(h))
        color_type = 2
    else:
        raw = b"".join(b"\x00" + img[y].astype(np.uint8).tobytes() for y in range(h))
        color_type = 0

    def chunk(tag: bytes, data: bytes) -> bytes:
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main() -> None:
    os.makedirs(GAME_DATA, exist_ok=True)
    h = build()
    norm = (h - HMIN) / (HMAX - HMIN)
    u16 = np.clip(np.round(norm * 65535.0), 0, 65535).astype("<u2")
    out = os.path.join(GAME_DATA, "island_height.u16")
    with open(out, "wb") as f:
        f.write(u16.tobytes())

    preview = (norm * 255.0).astype(np.uint8)
    write_png(os.path.join(HERE, "island_preview.png"), preview)

    # Hillshade, so relief and slope are readable when checking the layout by eye.
    gy, gx = np.gradient(h, EXTENT / GRID)
    shade = np.clip(0.62 - gx * 2.2 - gy * 1.5, 0.0, 1.0)
    hill = np.zeros((GRID, GRID, 3))
    water = h < SEA_LEVEL
    land_tint = np.stack([preview * 0.55, preview * 0.72, preview * 0.60], axis=-1) * shade[..., None]
    water_tint = np.stack([np.full_like(preview, 20.0)] * 3, axis=-1)
    hill = np.where(water[..., None], water_tint, land_tint)
    write_png(os.path.join(HERE, "island_hillshade.png"), hill.astype(np.uint8))

    layout = {
        "grid": GRID,
        "extent": EXTENT,
        "h_min": HMIN,
        "h_max": HMAX,
        "sea_level": SEA_LEVEL,
        "route": [{"x": p[0], "z": p[1], "y": p[2], "half_width": p[3]} for p in ROUTE],
        "drop_plateau": DROP_PLATEAU,
        "facility_pad": FACILITY_PAD,
        "extraction": {"center": EXTRACTION["center"], "height": 7.0},
        "marsh": MARSH,
    }
    with open(os.path.join(GAME_DATA, "island_layout.json"), "w") as f:
        json.dump(layout, f, indent=2)
        f.write("\n")

    print(f"wrote {out}  grid={GRID} extent={EXTENT}m cell={EXTENT / GRID:.3f}m")
    print(f"height range {h.min():.2f} .. {h.max():.2f}  sea={SEA_LEVEL}")
    above = (h > SEA_LEVEL).mean()
    print(f"land fraction {above:.3f}")
    report_route_slopes(h)


if __name__ == "__main__":
    main()
