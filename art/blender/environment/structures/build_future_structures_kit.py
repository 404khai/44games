"""Build the DROP futuristic-structures kit: the skyline pieces and the uplink hero interior.

Khai's brief: "futuristic structure design ... Include one hero structure with an interior (an
uplink station or observation tower)". These are the silhouette pieces that make a skyline read as
sci-fi at 90 m in fog -- free-span trusses, lattice masts, suspended walkways, antenna arrays and
skybridges -- plus the uplink station, whose 8 m bays hold a real interior with doors, a window
band, a console deck and its own lightning.

Grid: SPAN = 8.0 m, LEVEL = 4.5 m. The tower sections stack at 8 m, the skybridges and walkways
land on the 8 m grid, and the uplink bay is 8 x 8 m with 4 m walls.

    blender -b --factory-startup -P art/blender/environment/structures/build_future_structures_kit.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import kitlib as K

SPAN = 8.0
LEVEL = 4.5
WALL_H = 4.0

PALETTE = {
    "Hull": ("#D9DCD6", 0.45, 0.10),
    "HullDark": ("#9BA3A8", 0.48, 0.15),
    "Graphite": ("#1C1E21", 0.32, 0.40),
    "Steel": ("#B5BABD", 0.30, 1.00),
    "SteelDark": ("#34383D", 0.40, 0.90),
    "Cobalt": ("#1E35C8", 0.45, 0.00),
    "Navy": ("#0B1541", 0.40, 0.10),
    "Teal": ("#35D5D1", 0.45, 0.00),
    "Acid": ("#C8FF1E", 0.45, 0.00),
    "Orange": ("#FF6A1A", 0.45, 0.05),
    "Glass": ("#8DC1EC", 0.06, 0.10),
    "Void": ("#0A0B0D", 0.30, 0.00),
    "LensCool": ("#BCCCD3", 0.38, 0.00),
    "StripCool": ("#E8F4F8", 0.40, 0.00),
    "StripCyan": ("#22E0D6", 0.40, 0.00),
    "StripAcid": ("#C8FF1E", 0.40, 0.00),
    "StripRed": ("#FF2A3D", 0.40, 0.00),
    "StripViolet": ("#7A2CFF", 0.40, 0.00),
}
EMISSIVE = {"LensCool": 0.85, "StripCool": 2.0, "StripCyan": 2.3, "StripAcid": 2.4, "StripRed": 2.4,
            "StripViolet": 2.4}

kit = K.Kit("future", PALETTE, EMISSIVE)


def truss_section(name: str, height: float, half_b: float, half_t: float, legs: int = 4,
                  rail_material="Hull"):
    """A free-span lattice section: legs, X bracing, and a lit rail band up one corner."""
    p = kit.piece(name)
    bands = max(2, int(round(height / 2.0)))
    corners = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
    for sx, sy in corners:
        p.bar((sx * half_b, sy * half_b, 0), (sx * half_t, sy * half_t, height), 0.22,
              material=rail_material, square=True)
    for b in range(bands):
        t0, t1 = b / bands, (b + 1) / bands
        h0 = half_b + (half_t - half_b) * t0
        h1 = half_b + (half_t - half_b) * t1
        for i in range(4):
            sx0, sy0 = corners[i]
            sx1, sy1 = corners[(i + 1) % 4]
            a0 = (sx0 * h0, sy0 * h0, height * t0)
            a1 = (sx1 * h0, sy1 * h0, height * t0)
            b0 = (sx0 * h1, sy0 * h1, height * t1)
            b1 = (sx1 * h1, sy1 * h1, height * t1)
            p.bar(a0, b1, 0.10, material="SteelDark", square=True)
            p.bar(a1, b0, 0.10, material="SteelDark", square=True)
            p.bar(b0, b1, 0.12, material="SteelDark", square=True)
    # Lit vertical rail on the front corner: the mark that reads at 90 m in fog.
    p.bar((half_b * 0.9, -half_b * 0.9, 0), (half_t * 0.9, -half_t * 0.9, height), 0.07,
          material="StripCool")
    p.box((half_b * 2.4, half_b * 2.4, 0.16), loc=(0, 0, 0.08), material="SteelDark", bevel=0.008)
    return p


def tower_truss():
    p = truss_section("tower_truss_8m", 8.0, 2.0, 1.35, rail_material="Hull")
    for i in range(3):
        z = 1.6 + i * 2.6
        p.quad(2.6, 1.1, loc=(0, -1.95 + i * 0.05, z), material=kit.decal("decal_uplink_mark.png", 1.1))
    p.box((1.4, 1.4, 0.5), loc=(0, 0, 4.0), material="Graphite", bevel=0.01)
    return p


def mast_section():
    p = kit.piece("mast_section_8m")
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        p.bar((sx * 0.65, sy * 0.65, 0), (sx * 0.45, sy * 0.45, 8.0), 0.13, material="Hull",
              square=True)
    for b in range(4):
        z0, z1 = b * 2.0, (b + 1) * 2.0
        for i in range(4):
            a = i * math.pi / 2
            c = (math.cos(a) * 0.6, math.sin(a) * 0.6, z0)
            d = (math.cos(a + math.pi / 2) * 0.6, math.sin(a + math.pi / 2) * 0.6, z0)
            e = (math.cos(a + math.pi / 2) * 0.5, math.sin(a + math.pi / 2) * 0.5, z1)
            p.bar(c, e, 0.06, material="SteelDark", square=True)
            p.bar(d, (math.cos(a) * 0.5, math.sin(a) * 0.5, z1), 0.06, material="SteelDark",
                  square=True)
    for i in range(2):
        p.box((0.16, 0.16, 0.16), loc=(0.5, 0.5, 2.0 + i * 4.0), material="StripCyan", bevel=0.0)
    return p


def antenna_array():
    p = kit.piece("antenna_array")
    p.box((1.6, 1.6, 0.3), loc=(0, 0, 0.15), material="SteelDark", bevel=0.01)
    p.cyl(0.16, 2.4, loc=(0, 0, 1.4), segments=10, material="Steel")
    for i in range(3):
        a = i * 2.1
        z = 1.4 + i * 0.5
        p.cyl(0.9 - i * 0.12, 0.16, loc=(math.cos(a) * 0.5, math.sin(a) * 0.5, z),
              rot=(math.radians(35), a, 0), segments=18, material="Hull")
        p.cyl(0.5 - i * 0.08, 0.04, loc=(math.cos(a) * 0.55, math.sin(a) * 0.55, z + 0.06),
              rot=(math.radians(35), a, 0), segments=16, material="StripCyan")
    for i in range(4):
        a = i * math.pi / 2 + 0.4
        p.bar((0, 0, 0.3), (math.cos(a) * 1.1, math.sin(a) * 1.1, 2.0), 0.06,
              material="SteelDark", square=True)
    p.box((0.4, 0.4, 0.4), loc=(0, 0, 2.9), material="Graphite", bevel=0.008)
    p.box((0.3, 0.3, 0.08), loc=(0, 0, 3.14), material="StripRed", bevel=0.0)
    return p


def dish_mast():
    p = kit.piece("dish_mast_6m")
    p.cyl(0.14, 6.0, loc=(0, 0, 3.0), segments=10, material="Hull")
    for i in range(3):
        z = 1.2 + i * 1.9
        for k in range(3):
            a = k * 2.09
            p.bar((0, 0, z), (math.cos(a) * 0.8, math.sin(a) * 0.8, z + 0.9), 0.05,
                  material="SteelDark", square=True)
    p.cyl(1.35, 0.42, loc=(0.3, -0.4, 5.4), rot=(math.radians(52), 0.5, 0), segments=22,
          material="Hull")
    p.cyl(1.15, 0.06, loc=(0.36, -0.46, 5.46), rot=(math.radians(52), 0.5, 0), segments=20,
          material="StripCool")
    p.box((0.3, 0.3, 0.3), loc=(0, 0, 6.1), material="Graphite", bevel=0.006)
    return p


def skybridge(open_air: bool = False):
    name = "skybridge_8m_open" if open_air else "skybridge_8m"
    p = kit.piece(name)
    p.box((SPAN, 2.6, 0.3), loc=(0, 0, -0.15), material="Hull", bevel=0.014)
    p.box((SPAN, 2.2, 0.2), loc=(0, 0, 0.1), material="HullDark", bevel=0.008)
    for sy in (-1, 1):
        p.box((SPAN, 0.22, 0.35), loc=(0, sy * 1.3, -0.2), material="SteelDark", bevel=0.008)
        if open_air:
            p.rail(SPAN, loc=(0, sy * 1.2, 0.2), height=1.1, material="Steel",
                   post_material="SteelDark", spacing=2.0)
        else:
            p.box((SPAN, 0.2, 1.5), loc=(0, sy * 1.3, 0.95), material="Hull", bevel=0.01)
            p.box((SPAN - 0.6, 0.06, 1.0), loc=(0, sy * 1.3, 0.95), material="Glass", bevel=0.004)
            for i in range(4):
                p.box((0.1, 0.24, 1.5), loc=(-SPAN / 2 + SPAN * (i + 0.5) / 4, sy * 1.3, 0.95),
                      material="SteelDark", bevel=0.004)
            p.box((SPAN, 0.9, 0.22), loc=(0, sy * 1.3, 1.78), material="HullDark", bevel=0.008)
    if not open_air:
        p.box((SPAN, 2.7, 0.22), loc=(0, 0, 1.85), material="Hull", bevel=0.01)
        p.box((SPAN - 0.4, 0.5, 0.1), loc=(0, 0, 1.72), material="StripCool", bevel=0.0)
        for sx in (-1, 1):
            p.quad(2.2, 1.0, loc=(sx * 3.4, -1.38, 1.0), rot=(0, 0, 0),
                   material=kit.decal("decal_uplink_mark.png", 1.0))
    return p


def suspended_walkway():
    p = kit.piece("walkway_suspended_8m")
    p.box((SPAN, 1.8, 0.22), loc=(0, 0, -0.11), material="Graphite", bevel=0.012)
    for i in range(9):
        x = -SPAN / 2 + SPAN * (i + 0.5) / 9
        p.box((0.12, 1.7, 0.04), loc=(x, 0, 0.005), material="Steel", bevel=0.002)
    for sy in (-1, 1):
        p.box((SPAN, 0.08, 0.08), loc=(0, sy * 0.85, 1.05), material="Steel", bevel=0.004)
        p.box((SPAN, 0.06, 0.06), loc=(0, sy * 0.85, 0.55), material="Steel", bevel=0.004)
        for i in range(3):
            p.box((0.08, 0.08, 1.05), loc=(-SPAN / 2 + SPAN * (i + 0.5) / 3, sy * 0.85, 0.52),
                  material="SteelDark", bevel=0.004)
        p.box((SPAN, 0.05, 0.02), loc=(0, sy * 0.85, 1.2), material="StripCyan", bevel=0.0)
    for sx in (-1, 1):
        for k in range(2):
            p.bar((sx * SPAN / 2, -0.85 + k * 1.7, 1.1), (sx * SPAN / 2, 0, 3.2), 0.04,
                  material="Steel")
    return p


def uplink_shell():
    p = kit.piece("uplink_floor_8x8")
    p.box((SPAN, SPAN, 0.3), loc=(0, 0, -0.15), material="Graphite", bevel=0.014)
    p.box((SPAN - 1.2, SPAN - 1.2, 0.06), loc=(0, 0, 0.03), material="Navy", bevel=0.008)
    for i in range(3):
        x = -SPAN / 2 + SPAN * (i + 1) / 4
        p.box((0.06, SPAN - 0.6, 0.02), loc=(x, 0, 0.065), material="StripCyan", bevel=0.0)
    p.quad(2.0, 0.6, loc=(0, -3.2, 0.07), rot=(0, math.pi / 2, 0),
           material=kit.decal("decal_bay_07.png", 1.0))

    c = kit.piece("uplink_ceiling_8x8")
    c.box((SPAN, SPAN, 0.26), loc=(0, 0, 0.13), material="Hull", bevel=0.014)
    c.cyl(2.2, 0.3, loc=(0, 0, 0.0), segments=24, material="SteelDark")
    c.cyl(1.9, 0.06, loc=(0, 0, -0.16), segments=24, material="LensCool")
    for i in range(4):
        c.box((SPAN - 1.0, 0.14, 0.12), loc=(0, -SPAN / 2 + 1.0 + i * 2.0, -0.05),
              material="SteelDark", bevel=0.004)

    w = kit.piece("uplink_wall_8x4")
    w.box((SPAN, 0.2, WALL_H), loc=(0, 0, WALL_H / 2), material="Hull", bevel=0.014)
    w.box((SPAN, 0.24, 0.9), loc=(0, 0, 0.45), material="Navy", bevel=0.006)
    for i in range(3):
        w.box((0.06, 0.24, WALL_H), loc=(-SPAN / 2 + SPAN * (i + 1) / 4, 0, WALL_H / 2),
              material="HullDark", bevel=0.0)
    w.box((SPAN, 0.24, 0.1), loc=(0, 0, 1.2), material="StripCyan", bevel=0.0)
    w.band(SPAN - 0.1, 0.84, 2.34, "Cobalt", 0.2)
    w.box((SPAN, 0.24, 0.16), loc=(0, 0, WALL_H - 0.08), material="SteelDark", bevel=0.004)
    w.mark(3.4, 1.7, (0.4, 0.0, 2.62), kit.decal("decal_uplink_mark.png", 1.2), 0.2)

    win = kit.piece("uplink_window_8x4")
    win.box((SPAN, 0.2, 1.0), loc=(0, 0, 0.5), material="Hull", bevel=0.012)
    win.box((SPAN, 0.2, 0.7), loc=(0, 0, WALL_H - 0.35), material="Hull", bevel=0.012)
    win.box((SPAN - 0.2, 0.06, WALL_H - 1.7), loc=(0, 0, 1.0 + (WALL_H - 1.7) / 2),
            material="Glass", bevel=0.004)
    for i in range(5):
        win.box((0.09, 0.22, WALL_H - 1.7), loc=(-SPAN / 2 + 0.1 + i * (SPAN - 0.2) / 4, 0,
                                                 1.0 + (WALL_H - 1.7) / 2), material="SteelDark",
                bevel=0.004)
    win.rail(SPAN - 1.0, loc=(0, -0.5, 0.0), height=1.05, material="Steel",
             post_material="SteelDark", spacing=2.0)

    ring = kit.piece("uplink_ring_8x8")
    ring.cyl(4.0, 0.35, loc=(0, 0, 0.1), segments=32, material="Hull")
    ring.cyl(3.6, 0.06, loc=(0, 0, 0.3), segments=32, material="StripCyan")
    for i in range(8):
        a = i * math.pi / 4
        ring.box((0.24, 0.24, 0.5), loc=(math.cos(a) * 3.8, math.sin(a) * 3.8, 0.25),
                 material="SteelDark", bevel=0.006)

    door = kit.piece("uplink_door_8x4")
    for sx in (-1, 1):
        door.box((2.2, 0.2, WALL_H), loc=(sx * 2.9, 0, WALL_H / 2), material="Hull", bevel=0.012)
    door.box((3.6, 0.2, WALL_H - 3.4), loc=(0, 0, 3.4 + (WALL_H - 3.4) / 2), material="Hull",
             bevel=0.012)
    for sx in (-1, 1):
        door.box((0.18, 0.3, 3.4), loc=(sx * 1.74, 0, 1.7), material="SteelDark", bevel=0.006)
        door.box((0.36, 0.26, 3.4), loc=(sx * 1.48, -0.02, 1.7), material="Acid", bevel=0.004)
    door.box((3.8, 0.3, 0.22), loc=(0, 0, 3.42), material="SteelDark", bevel=0.006)
    door.box((3.4, 0.06, 0.08), loc=(0, -0.14, 3.28), material="StripAcid", bevel=0.0)
    # The wall is placed with a half turn, which mirrors the decal's own U axis: mirror the UVs
    # back so the lettering reads from the approach instead of backwards.
    door.quad(2.6, 1.3, loc=(0, -0.11, 3.85), mirror=True,
              material=kit.decal("decal_uplink_mark.png", 1.2))
    door.quad(0.6, 0.9, loc=(1.9, -0.15, 1.7), mirror=True,
              material=kit.decal("decal_clearance_c2.png", 1.1))

    leaf = kit.piece("door_leaf_future")
    w, h = 3.4, 3.3
    with leaf.local((0, 0, 0)):
        leaf.box((w, 0.16, h), loc=(w / 2, 0, h / 2), material="Hull", bevel=0.008)
        leaf.box((w - 0.4, 0.18, 0.6), loc=(w / 2, 0, 0.4), material="SteelDark", bevel=0.006)
        leaf.box((0.5, 0.18, h - 1.0), loc=(w - 0.35, 0, h / 2), material="SteelDark", bevel=0.006)
        leaf.box((1.8, 0.1, 0.08), loc=(w / 2, -0.1, h * 0.45), material="StripAcid", bevel=0.0)
        leaf.quad(1.6, 0.8, loc=(w * 0.45, -0.086, h * 0.68),
                  material=kit.decal("decal_uplink_mark.png", 1.1))

    console = kit.piece("uplink_console")
    console.box((2.6, 1.0, 0.14), loc=(0, 0, 1.15), material="Graphite", bevel=0.008)
    for sx in (-1, 1):
        console.box((0.2, 0.9, 1.1), loc=(sx * 1.2, 0, 0.55), material="Hull", bevel=0.006)
    console.box((2.4, 0.96, 0.16), loc=(0, 0, 0.95), material="HullDark", bevel=0.006)
    for i in range(2):
        console.box((1.1, 0.04, 0.55), loc=(-0.6 + i * 1.2, -0.5, 1.45), rot=(0.32, 0, 0),
                    material="Void", bevel=0.004)
        console.box((1.0, 0.02, 0.46), loc=(-0.6 + i * 1.2, -0.53, 1.45), rot=(0.32, 0, 0),
                    material="StripCyan", bevel=0.0)
    console.box((2.2, 0.06, 0.05), loc=(0, -0.52, 1.2), material="StripAcid", bevel=0.0)
    console.quad(1.2, 0.3, loc=(0, -0.51, 1.02), rot=(0.32, 0, 0),
                 material=kit.decal("decal_uplink_mark.png", 1.0))

    core = kit.piece("uplink_core_8x8")
    core.cyl(0.55, 3.0, loc=(0, 0, 1.5), segments=16, material="Steel")
    for i in range(5):
        core.cyl(0.75, 0.1, loc=(0, 0, 0.5 + i * 0.55), segments=16, material="StripCyan")
    core.cyl(1.2, 0.2, loc=(0, 0, 3.1), segments=16, material="Graphite")
    for i in range(3):
        a = i * 2.09
        core.bar((math.cos(a) * 1.6, math.sin(a) * 1.6, 0), (0, 0, 2.6), 0.08,
                 material="SteelDark", square=True)
    return p


def pylon_fin():
    p = kit.piece("pylon_fin_8m")
    p.box((0.5, 2.2, 8.0), loc=(0, 0, 4.0), material="Hull", bevel=0.014)
    p.box((0.54, 0.5, 8.0), loc=(0, -0.85, 4.0), material="SteelDark", bevel=0.008)
    for i in range(5):
        p.box((0.54, 2.24, 0.12), loc=(0, 0, 1.0 + i * 1.5), material="SteelDark", bevel=0.004)
    # A narrow cyan edge, not a floodlight: the fin must read as a lit pylon at 90 m without
    # blowing out when the camera walks past it.
    p.box((0.54, 0.10, 7.4), loc=(0, -1.18, 4.0), material="StripCyan", bevel=0.0)
    return p


def arch_span():
    p = kit.piece("arch_span_8m")
    seg = 8
    for i in range(seg):
        t0, t1 = i / seg, (i + 1) / seg
        p0 = (-SPAN / 2 + SPAN * t0, 0, 4.0 * math.sin(math.pi * t0))
        p1 = (-SPAN / 2 + SPAN * t1, 0, 4.0 * math.sin(math.pi * t1))
        p.bar(p0, p1, 0.28, material="Hull", square=True)
        p.bar((p0[0], 0, 0), (p1[0], 0, 0), 0.3, material="SteelDark", square=True)
    for i in range(1, seg):
        t = i / seg
        x = -SPAN / 2 + SPAN * t
        p.bar((x, 0, 0), (x, 0, 4.0 * math.sin(math.pi * t)), 0.12, material="SteelDark",
              square=True)
    for sy in (-1, 1):
        p.box((SPAN, 0.4, 0.4), loc=(0, sy * 1.2, 0.2), material="SteelDark", bevel=0.008)
    p.box((SPAN, 2.4, 0.2), loc=(0, 0, -0.1), material="Graphite", bevel=0.008)
    return p


def cantilever():
    p = kit.piece("cantilever_8m")
    p.box((SPAN, 3.0, 0.3), loc=(0, -1.5, -0.15), material="Hull", bevel=0.012)
    p.box((SPAN, 0.16, 1.15), loc=(0, -2.95, 0.57), material="Hull", bevel=0.008)
    p.box((0.16, 3.0, 1.15), loc=(-SPAN / 2 + 0.08, -1.5, 0.57), material="Hull", bevel=0.008)
    p.box((0.16, 3.0, 1.15), loc=(SPAN / 2 - 0.08, -1.5, 0.57), material="Hull", bevel=0.008)
    for i in range(3):
        p.box((SPAN, 0.14, 0.14), loc=(0, -2.2 + i * 0.7, -0.3), material="SteelDark", bevel=0.004)
    for sx in (-1, 1):
        p.bar((sx * 3.0, -0.2, -0.3), (sx * 3.0, -2.6, -1.6), 0.2, material="SteelDark",
              square=True)
    p.quad(2.0, 0.3, loc=(0, -3.03, 0.4), material=kit.decal("decal_chevrons_acid.png", 1.0))
    return p


def glass_parapet():
    p = kit.piece("parapet_glass_8m")
    p.box((SPAN, 0.16, 0.25), loc=(0, 0, 0.12), material="Hull", bevel=0.006)
    p.box((SPAN - 0.2, 0.05, 1.1), loc=(0, 0, 0.7), material="Glass", bevel=0.004)
    p.box((SPAN, 0.12, 0.1), loc=(0, 0, 1.28), material="SteelDark", bevel=0.004)
    for i in range(4):
        p.box((0.1, 0.16, 1.2), loc=(-SPAN / 2 + 0.1 + i * (SPAN - 0.2) / 3, 0, 0.65),
              material="SteelDark", bevel=0.004)
    p.box((SPAN, 0.06, 0.03), loc=(0, 0, 1.3), material="StripCyan", bevel=0.0)
    return p


def stairs():
    p = kit.piece("stair_future_4m5")
    p.stairs(1.6, 0.25, 0.36, 18, material="Graphite", stringer_material="SteelDark")
    run, rise = 0.36 * 18, 0.25 * 18
    for sx in (-1, 1):
        p.bar((sx * 0.82, 0, 1.05), (sx * 0.82, run, rise + 1.05), 0.07, material="Steel",
              square=True)
        for frac in (0.0, 0.3, 0.6, 1.0):
            p.box((0.06, 0.06, 1.05), loc=(sx * 0.82, run * frac, rise * frac + 0.52),
                  material="SteelDark", bevel=0.004)
        p.box((0.06, run, 0.03), loc=(sx * 0.82, run / 2, rise / 2 - 0.15), material="StripCyan",
              bevel=0.0)
    return p


def lights():
    b = kit.piece("light_beacon")
    b.cyl(0.16, 0.5, loc=(0, 0, 0.25), segments=12, material="Graphite")
    b.cyl(0.14, 0.24, loc=(0, 0, 0.52), segments=12, material="StripRed")
    s = kit.piece("light_strip_8m")
    s.box((SPAN - 0.6, 0.2, 0.1), loc=(0, 0, 0.05), material="SteelDark", bevel=0.004)
    s.box((SPAN - 0.8, 0.12, 0.03), loc=(0, 0, 0.0), material="StripCool", bevel=0.0)
    d = kit.piece("light_deck")
    d.box((0.6, 0.6, 0.16), loc=(0, 0, 0.08), material="SteelDark", bevel=0.006)
    d.box((0.5, 0.5, 0.04), loc=(0, 0, 0.0), material="StripCyan", bevel=0.0)
    r = kit.piece("beacon_ring")
    r.cyl(0.6, 0.12, loc=(0, 0, 0.06), segments=20, material="SteelDark")
    r.cyl(0.52, 0.05, loc=(0, 0, 0.14), segments=20, material="StripRed")
    return b


def cable():
    p = kit.piece("cable_stay_12m")
    p.bar((0, 0, 0), (0, 0, 12.0), 0.05, material="Steel", segments=6)
    p.cyl(0.12, 0.18, loc=(0, 0, 0.09), segments=8, material="SteelDark")
    p.cyl(0.12, 0.18, loc=(0, 0, 11.91), segments=8, material="SteelDark")
    return p


def build():
    tower_truss()
    mast_section()
    antenna_array()
    dish_mast()
    skybridge()
    skybridge(open_air=True)
    suspended_walkway()
    uplink_shell()
    pylon_fin()
    arch_span()
    cantilever()
    glass_parapet()
    stairs()
    cable()
    lights()


if __name__ == "__main__":
    build()
    K.run(kit, os.path.join(K.ROOT, "game", "assets", "environment", "structures",
                            "future_structures", "future_structures_kit.glb"),
          os.path.join(K.HERE, "future_structures_kit.blend"))
