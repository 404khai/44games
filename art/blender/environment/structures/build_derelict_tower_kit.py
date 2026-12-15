"""Build the DROP abandoned-tall-building kit: decayed mid-century brutalist office tower.

Khai's brief: "abandoned tall buildings ... with doors and areas I can enter". The kit is an office
tower that failed: open floor plates, collapsed slabs with exposed rebar, a stair core, service
shafts, curtain walls with most of the glass gone, wind-blown interiors and a rooftop plant room.

Grid: BAY = 6.0 m, LEVEL = 3.6 m floor to floor, slab 0.34 m, wall height 3.26 m so the slab above
closes the floor. Pieces stand on the floor line at their origin; walls span the bay edge with
their thickness in Y. Door leaves hinge at the piece origin and extend along +X.

Brutalist construction: exposed concrete everything, one colour change per construction seam, and
the graphics (floor number, condemned notices) painting on the concrete rather than greebling it.

    blender -b --factory-startup -P art/blender/environment/structures/build_derelict_tower_kit.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import kitlib as K

BAY = 6.0
LEVEL = 3.6
SLAB = 0.34
WALL_H = LEVEL - SLAB
WALL_T = 0.20

PALETTE = {
    "Concrete": ("#6B7177", 0.75, 0.00),
    "ConcreteDark": ("#4A4F54", 0.78, 0.00),
    "ConcreteLight": ("#9AA0A3", 0.72, 0.00),
    "ConcreteStain": ("#5E5A50", 0.80, 0.00),
    "Steel": ("#8E9499", 0.40, 1.00),
    "SteelDark": ("#34383D", 0.45, 0.90),
    "Rebar": ("#7A4A2A", 0.70, 0.50),
    "Glass": ("#33474F", 0.07, 0.20),
    "WindowLit": ("#FFC98A", 0.30, 0.00),
    "Paint": ("#B9BEB8", 0.60, 0.00),
    "Graphite": ("#1C1E21", 0.35, 0.30),
    "Void": ("#0A0B0D", 0.30, 0.00),
    "Hazard": ("#FFD21F", 0.45, 0.05),
    "Acid": ("#C8FF1E", 0.45, 0.00),
    "Foliage": ("#2F4A3F", 0.70, 0.00),
    "StripCool": ("#E8F4F8", 0.40, 0.00),
    "StripRed": ("#FF2A3D", 0.40, 0.00),
    "StripAcid": ("#C8FF1E", 0.40, 0.00),
}
EMISSIVE = {"WindowLit": 2.2, "StripCool": 3.5, "StripRed": 3.0, "StripAcid": 3.0}

kit = K.Kit("derelict", PALETTE, EMISSIVE)


def slab(name: str, w=BAY, d=BAY, ribs=True, hazard_edge=False):
    p = kit.piece(name)
    p.box((w, d, SLAB), loc=(0, 0, -SLAB / 2), material="Concrete", bevel=0.02)
    # Coffered soffit: the ribs are the construction, so the colour change follows them.
    if ribs:
        count = max(2, int(round(d / 1.5)))
        for i in range(count):
            y = -d / 2 + d * (i + 0.5) / count
            p.box((w - 0.3, 0.22, 0.16), loc=(0, y, -SLAB - 0.06), material="ConcreteDark",
                  bevel=0.008)
        p.box((0.3, d - 0.3, 0.18), loc=(0, 0, -SLAB - 0.07), material="ConcreteDark", bevel=0.008)
    p.box((w, 0.06, 0.05), loc=(0, -d / 2 + 0.06, 0.01), material="SteelDark", bevel=0.004)
    if hazard_edge:
        p.quad(w - 0.4, 0.18, loc=(0, -d / 2 + 0.011, 0.16),
               material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def slab_broken():
    """The signature piece: a floor plate with the far corner torn out and rebar hanging."""
    p = kit.piece("slab_6x6_broken")
    # Solid L: a 3.6 m strip across the west side, then 2.4 m along the south edge.
    p.box((3.6, BAY, SLAB), loc=(-1.2, 0, -SLAB / 2), material="Concrete", bevel=0.02)
    p.box((2.4, 3.6, SLAB), loc=(1.8, -1.2, -SLAB / 2), material="Concrete", bevel=0.02)
    # The fracture itself: jagged chunks stepping down into the hole.
    for i in range(5):
        t = i / 4.0
        x = 0.6 + t * 0.55
        p.box((0.32, 1.9 - t * 0.5, SLAB * (1.0 - t * 0.35)),
              loc=(x, 0.6 - t * 0.7, -SLAB / 2 - t * 0.06), rot=(0, 0, t * 0.5),
              material="ConcreteDark", bevel=0.008)
    for i in range(4):
        t = i / 3.0
        y = 0.6 + t * 0.6
        p.box((1.9 - t * 0.6, 0.30, SLAB * (1.0 - t * 0.3)),
              loc=(1.2 - t * 0.5, y, -SLAB / 2 - t * 0.05), rot=(0, 0, -t * 0.4),
              material="ConcreteDark", bevel=0.008)
    # Rebar: bent bars out of the break, and a bundle hanging under the intact plate.
    for i in range(7):
        a = -0.6 + i * 0.22
        p.bar((0.65, 0.55 + i * 0.28, -0.12), (0.30 + i * 0.04, 0.85 + i * 0.30, -0.52),
              0.022, material="Rebar")
        p.bar((1.15 + i * 0.22, 0.62, -0.12), (1.35 + i * 0.24, 0.95, -0.58), 0.022,
              material="Rebar")
    for i in range(4):
        p.bar((-1.9 + i * 0.4, 2.4, -SLAB - 0.03), (-2.3 + i * 0.5, 3.2, -SLAB - 0.9), 0.018,
              material="Rebar")
    p.quad(1.6, 0.9, loc=(-2.1, -3.001, 0.5), rot=(0, 0, 0),
           material=kit.decal("decal_derelict_noentry.png", 1.2))
    return p


def column():
    p = kit.piece("column_3m6")
    p.box((0.7, 0.7, WALL_H), loc=(0, 0, WALL_H / 2), material="Concrete", bevel=0.02)
    for z in (0.0, WALL_H - 0.24):
        p.box((0.86, 0.86, 0.24), loc=(0, 0, z + 0.12), material="ConcreteDark", bevel=0.012)
    p.box((0.74, 0.74, 0.10), loc=(0, 0, 1.6), material="ConcreteDark", bevel=0.006)
    p.quad(0.6, 0.1, loc=(0, -0.361, 2.2), material=kit.decal("decal_hazard_band.png", 0.9))
    return p


def wall(name: str, damaged=False, solid=True):
    p = kit.piece(name)
    if not damaged:
        p.box((BAY, WALL_T, WALL_H), loc=(0, 0, WALL_H / 2), material="Concrete", bevel=0.012)
        for i in range(3):
            x = -BAY / 2 + BAY * (i + 1) / 4
            p.box((0.05, WALL_T + 0.02, WALL_H), loc=(x, 0, WALL_H / 2), material="ConcreteDark",
                  bevel=0.004)
        p.box((BAY, WALL_T + 0.02, 0.06), loc=(0, 0, 0.9), material="ConcreteDark", bevel=0.004)
        p.band(BAY, 0.44, 1.06, "Acid", WALL_T, proud=0.03)
        p.mark(3.0, 1.5, (0.9, 0.0, 1.9), kit.decal("decal_floor_l07.png", 1.0), WALL_T)
    else:
        # A blown-out wall: two piers, a spandrel and ragged material between them.
        for sx in (-1, 1):
            p.box((1.3, WALL_T, WALL_H), loc=(sx * 2.35, 0, WALL_H / 2), material="Concrete",
                  bevel=0.012)
        p.box((3.4, WALL_T, 0.7), loc=(0, 0, WALL_H - 0.35), material="Concrete", bevel=0.012)
        p.box((3.4, WALL_T, 0.55), loc=(0, 0, 0.27), material="Concrete", bevel=0.012)
        for i in range(6):
            t = i / 5.0
            p.box((0.42, WALL_T * 0.9, 0.5 + t * 0.6),
                  loc=(-1.4 + t * 2.8, 0, 0.55 + t * 0.25), rot=(0, 0, 0.2 - t * 0.4),
                  material="ConcreteDark", bevel=0.008)
        for i in range(5):
            p.bar((-1.2 + i * 0.6, 0.02, WALL_H - 0.7), (-1.0 + i * 0.65, 0.04, 0.6), 0.02,
                  material="Rebar")
        p.mark(1.4, 0.5, (-1.9, 0.0, 1.4), kit.decal("decal_derelict_noentry.png", 1.1), WALL_T)
    return p


def window_wall(lit: bool = False):
    """Curtain wall: the mullion grid survived, most of the glass did not.

    `lit` swaps the surviving panes for an emissive warmth, so a floor still has power when the
    tower is seen at distance; the broken cells stay broken either way.
    """
    p = kit.piece("window_wall_6x3_3_lit" if lit else "window_wall_6x3_3")
    pane = "WindowLit" if lit else "Glass"
    p.box((BAY, WALL_T, 0.55), loc=(0, 0, 0.275), material="Concrete", bevel=0.012)
    p.box((BAY, WALL_T, 0.55), loc=(0, 0, WALL_H - 0.275), material="Concrete", bevel=0.012)
    for sx in (-1, 1):
        p.box((0.55, WALL_T, WALL_H), loc=(sx * (BAY / 2 - 0.275), 0, WALL_H / 2),
              material="Concrete", bevel=0.012)
    cols, rows = 4, 3
    glass_w = (BAY - 1.1) / cols
    glass_h = (WALL_H - 1.1) / rows
    broken = {(0, 0), (1, 2), (2, 1), (3, 0), (0, 2)}
    for c in range(cols):
        for r in range(rows):
            cx = -BAY / 2 + 0.55 + glass_w * (c + 0.5)
            cz = 0.55 + glass_h * (r + 0.5)
            if (c, r) not in broken:
                p.box((glass_w - 0.05, 0.03, glass_h - 0.05), loc=(cx, 0, cz),
                      material=pane, bevel=0.002)
            else:
                # Shards left in the frame plus a hazard mark on the spandrel.
                for k in range(3):
                    p.box((glass_w * (0.12 + 0.08 * k), 0.03, 0.22),
                          loc=(cx - glass_w * 0.3 + k * glass_w * 0.24, 0, cz + glass_h * 0.34),
                          rot=(0, 0, 0.3 * (k - 1)), material="Glass", bevel=0.001)
    for c in range(cols + 1):
        cx = -BAY / 2 + 0.55 + glass_w * c
        p.box((0.09, WALL_T * 0.8, WALL_H - 1.0), loc=(cx, 0, WALL_H / 2), material="SteelDark",
              bevel=0.004)
    for r in range(rows + 1):
        cz = 0.55 + glass_h * r
        p.box((BAY - 1.0, WALL_T * 0.8, 0.09), loc=(0, 0, cz), material="SteelDark", bevel=0.004)
    p.quad(2.4, 0.3, loc=(0, -WALL_T / 2 - 0.008, 0.42), rot=(0, 0, math.pi),
           material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def door_set():
    p = kit.piece("door_frame_6x3_3")
    for sx in (-1, 1):
        p.box((1.6, WALL_T, WALL_H), loc=(sx * 2.2, 0, WALL_H / 2), material="Concrete",
              bevel=0.012)
    p.box((2.8, WALL_T, WALL_H - 2.5), loc=(0, 0, 2.5 + (WALL_H - 2.5) / 2), material="Concrete",
          bevel=0.012)
    # Demolished leaf frame: a rusted steel jamb that a runner can slam.
    for sx in (-1, 1):
        p.box((0.12, WALL_T + 0.06, 2.5), loc=(sx * 1.46, 0, 1.25), material="SteelDark",
              bevel=0.006)
    p.box((3.04, WALL_T + 0.06, 0.12), loc=(0, 0, 2.52), material="SteelDark", bevel=0.006)
    p.box((0.24, 0.05, 0.34), loc=(1.72, -WALL_T / 2 - 0.03, 1.2), material="Graphite",
          bevel=0.006)
    p.mark(0.9, 0.32, (-0.4, 0.0, 1.6), kit.decal("decal_floor_l07.png", 1.0), WALL_T)
    leaf = kit.piece("door_leaf_derelict")
    with leaf.local((0, 0, 0)):
        leaf.box((1.55, 0.06, 2.46), loc=(0.775, 0, 1.23), material="Steel", bevel=0.006)
        for i in range(3):
            leaf.box((1.35, 0.08, 0.08), loc=(0.775, 0, 0.4 + i * 0.7), material="SteelDark",
                     bevel=0.004)
        leaf.quad(0.8, 0.3, loc=(0.775, -0.036, 1.7),
                  material=kit.decal("decal_derelict_noentry.png", 1.0))
        leaf.box((0.12, 0.06, 0.12), loc=(1.4, -0.06, 1.05), material="SteelDark", bevel=0.004)
    return p


def stairs():
    p = kit.piece("stair_core_flight")
    steps, rise, run = 16, 0.225, 0.30
    p.stairs(1.8, rise, run, steps, material="Concrete", stringer_material="ConcreteDark")
    for sx in (-1, 1):
        p.bar((sx * 0.92, 0, 1.0), (sx * 0.92, run * steps, rise * steps + 1.0), 0.07,
              material="SteelDark", square=True)
        for frac in (0.0, 0.33, 0.66, 1.0):
            p.box((0.07, 0.07, 1.0), loc=(sx * 0.92, run * steps * frac,
                                          rise * steps * frac + 0.5), material="SteelDark",
                  bevel=0.006)
    p.quad(1.2, 0.4, loc=(0, 0.02, 1.5), rot=(0, 0, math.pi),
           material=kit.decal("decal_chevrons_acid.png", 1.2))
    return p


def landing():
    p = kit.piece("stair_core_landing")
    p.box((BAY, 3.0, SLAB), loc=(0, 0, -SLAB / 2), material="Concrete", bevel=0.02)
    for i in range(2):
        p.box((BAY - 0.4, 0.2, 0.14), loc=(0, -0.8 + i * 1.6, -SLAB - 0.07),
              material="ConcreteDark", bevel=0.006)
    p.box((BAY, 0.14, 1.05), loc=(0, -1.45, 0.52), material="SteelDark", bevel=0.006)
    for i in range(3):
        p.box((0.1, 0.16, 1.05), loc=(-2.0 + i * 2.0, -1.45, 0.52), material="Concrete",
              bevel=0.004)
    return p


def shaft():
    """The service shaft: an open hoistway you can climb, drop down, and mantle out of."""
    p = kit.piece("service_shaft_6x6")
    p.box((BAY, 0.4, SLAB), loc=(0, -BAY / 2 + 0.2, -SLAB / 2), material="Concrete", bevel=0.02)
    p.box((0.4, BAY, SLAB), loc=(-BAY / 2 + 0.2, 0, -SLAB / 2), material="Concrete", bevel=0.02)
    for sy in (-1, 1):
        p.box((BAY, WALL_T, WALL_H), loc=(0, sy * (BAY / 2 - WALL_T / 2), WALL_H / 2),
              material="ConcreteDark", bevel=0.012)
    p.box((WALL_T, BAY, WALL_H), loc=(-(BAY / 2 - WALL_T / 2), 0, WALL_H / 2),
          material="ConcreteDark", bevel=0.012)
    p.ladder(WALL_H + 0.4, loc=(-1.2, 2.4, 0), width=0.5, cage=True, material="Steel",
             rung_material="SteelDark")
    for i in range(2):
        p.pipe((-1.4, -1.4 + i * 0.7, 0), (-1.4, -1.4 + i * 0.7, WALL_H), 0.11,
               material="SteelDark", flange_material="Rebar", flanges=2, segments=10)
    p.quad(2.2, 0.5, loc=(0, -BAY / 2 + 0.011, 1.9),
           material=kit.decal("decal_derelict_noentry.png", 1.1))
    return p


def joist():
    p = kit.piece("joist_6m")
    p.box((0.06, BAY, 0.44), loc=(-0.11, 0, 0), material="Steel", bevel=0.004)
    p.box((0.06, BAY, 0.44), loc=(0.11, 0, 0), material="Steel", bevel=0.004)
    p.box((0.22, BAY, 0.05), loc=(0, 0, 0.20), material="Steel", bevel=0.004)
    p.box((0.22, BAY, 0.05), loc=(0, 0, -0.20), material="Steel", bevel=0.004)
    return p


def parapet(name: str, length=BAY):
    p = kit.piece(name)
    p.box((length, 0.30, 1.15), loc=(0, 0, 0.575), material="Concrete", bevel=0.014)
    p.box((length, 0.36, 0.10), loc=(0, 0, 1.16), material="ConcreteDark", bevel=0.006)
    p.quad(length - 0.6, 0.22, loc=(0, -0.156, 0.62),
           material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def parapet_corner():
    p = kit.piece("parapet_corner")
    p.box((3.0, 0.30, 1.15), loc=(-1.5, 0, 0.575), material="Concrete", bevel=0.014)
    p.box((0.30, 3.0, 1.15), loc=(0, 0, 0.575), material="Concrete", bevel=0.014)
    p.box((3.06, 0.36, 0.10), loc=(-1.5, 0, 1.16), material="ConcreteDark", bevel=0.006)
    p.box((0.36, 3.06, 0.10), loc=(0, 0, 1.16), material="ConcreteDark", bevel=0.006)
    return p


def roof_plant_room():
    p = kit.piece("roof_plant_room")
    p.box((BAY, 4.0, 0.18), loc=(0, 1.0, 0.09), material="ConcreteDark", bevel=0.01)
    for sy in (0, 1):
        p.box((BAY, WALL_T, 3.0), loc=(0, 1.0 + (1.0 if sy else -1.0), 1.5),
              material="Concrete", bevel=0.012)
    for sx in (-1, 1):
        p.box((WALL_T, 4.0, 3.0), loc=(sx * (BAY / 2 - WALL_T / 2), 1.0, 1.5),
              material="Concrete", bevel=0.012)
    p.box((BAY, 4.0, 0.18), loc=(0, 1.0, 3.05), material="ConcreteDark", bevel=0.01)
    # Louver bank on the front face and a door opening on the west end.
    for i in range(5):
        p.box((2.2, 0.06, 0.16), loc=(0.6, -0.16, 0.8 + i * 0.28), rot=(0.5, 0, 0),
              material="SteelDark", bevel=0.004)
    p.box((0.9, 0.06, 2.0), loc=(-2.0, -0.16, 1.0), material="Void", bevel=0.004)
    p.box((1.1, 0.10, 0.12), loc=(-2.0, -0.14, 2.06), material="SteelDark", bevel=0.004)
    p.quad(1.6, 0.4, loc=(1.6, -0.13, 2.3), material=kit.decal("decal_derelict_noentry.png", 1.0))
    p.cyl(0.55, 0.9, loc=(1.6, 1.6, 0.6), segments=14, material="SteelDark")
    p.box((0.6, 0.6, 1.1), loc=(-1.4, 2.0, 0.55), material="Steel", bevel=0.008)
    return p


def roof_ac():
    p = kit.piece("roof_ac_unit")
    p.box((2.0, 1.4, 1.1), loc=(0, 0, 0.55), material="ConcreteLight", bevel=0.012)
    p.box((2.04, 1.44, 0.12), loc=(0, 0, 1.14), material="ConcreteDark", bevel=0.006)
    p.cyl(0.45, 0.10, loc=(0.4, 0, 1.22), segments=16, material="SteelDark")
    for i in range(6):
        p.box((1.6, 0.04, 0.08), loc=(0, -0.72, 0.3 + i * 0.14), material="SteelDark",
              bevel=0.002)
    p.quad(1.0, 0.3, loc=(-0.4, -0.71, 0.75), material=kit.decal("decal_pixel_glyph.png", 1.0))
    return p


def roof_tank():
    p = kit.piece("roof_water_tank")
    p.box((2.4, 2.4, 0.25), loc=(0, 0, 0.125), material="ConcreteDark", bevel=0.01)
    p.cyl(1.05, 2.4, loc=(0, 0, 1.45), segments=18, material="ConcreteStain")
    p.cyl(1.09, 0.14, loc=(0, 0, 2.55), segments=18, material="SteelDark")
    p.cyl(1.09, 0.14, loc=(0, 0, 0.5), segments=18, material="SteelDark")
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.bar((sx * 0.75, sy * 0.75, 0.25), (sx * 0.95, sy * 0.95, 1.0), 0.08,
                  material="SteelDark", square=True)
    p.ladder(2.8, loc=(1.12, 0.6, 0.2), width=0.45, material="Steel", rung_material="SteelDark")
    return p


def balcony():
    p = kit.piece("balcony_6x2")
    p.box((BAY, 2.0, 0.24), loc=(0, -1.0, -0.12), material="Concrete", bevel=0.014)
    p.box((BAY, 0.16, 1.1), loc=(0, -1.95, 0.55), material="ConcreteLight", bevel=0.01)
    for sx in (-1, 1):
        p.box((0.16, 2.0, 1.1), loc=(sx * (BAY / 2 - 0.08), -1.0, 0.55), material="ConcreteLight",
              bevel=0.01)
    for sx in (-1, 1):
        p.bar((sx * 2.0, -0.4, -0.24), (sx * 2.0, -1.6, -1.4), 0.16, material="ConcreteDark",
              square=True)
    return p


def ledge():
    """A low concrete barrier: the vault and mantle target threaded through the floors."""
    p = kit.piece("ledge_6m")
    p.box((BAY, 0.5, 0.85), loc=(0, 0, 0.425), material="Concrete", bevel=0.014)
    p.box((BAY, 0.34, 0.26), loc=(0, 0, 0.98), material="ConcreteDark", bevel=0.01)
    for sx in (-1, 1):
        p.box((0.5, 0.4, 0.12), loc=(sx * 1.6, 0, 1.10), material="SteelDark", bevel=0.004)
    p.quad(2.4, 0.24, loc=(0, -0.256, 0.55), material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def rail():
    p = kit.piece("rail_6m")
    p.rail(BAY, height=1.05, material="Steel", post_material="SteelDark", spacing=2.0)
    return p


def debris():
    p = kit.piece("debris_pile")
    p.box((2.4, 2.0, 0.32), loc=(0, 0, 0.16), rot=(0, 0, 0.3), material="ConcreteDark",
          bevel=0.01)
    for i in range(7):
        a = i * 1.9
        p.box((0.5 + 0.2 * (i % 3), 0.36, 0.22 + 0.06 * (i % 2)),
              loc=(math.sin(a) * 0.75, math.cos(a) * 0.65, 0.34 + 0.1 * (i % 3)),
              rot=(0.1 * i, 0.2 * i, a), material="Concrete", bevel=0.008)
    for i in range(4):
        p.bar((-0.8 + i * 0.5, -0.6, 0.1), (-0.5 + i * 0.6, 0.7, 0.75), 0.02, material="Rebar")
    for i in range(3):
        p.box((0.5, 0.5, 0.12), loc=(0.7 - i * 0.35, 0.5, 0.05), material="Paint", bevel=0.004)
    return p


def cover(name: str, height: float):
    p = kit.piece(name)
    p.box((2.4, 0.9, height - 0.2), loc=(0, 0, (height - 0.2) / 2), material="Concrete",
          bevel=0.012)
    p.box((2.44, 0.94, 0.2), loc=(0, 0, height - 0.1), material="ConcreteDark", bevel=0.008)
    p.quad(1.4, 0.28, loc=(0, -0.456, height * 0.55),
           material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def dressing():
    p = kit.piece("crate_1_2")
    p.box((1.2, 1.2, 1.2), loc=(0, 0, 0.6), material="Paint", bevel=0.01)
    p.box((1.22, 0.10, 0.10), loc=(0, 0, 0.16), material="SteelDark", bevel=0.004)
    p.quad(0.7, 0.4, loc=(0, -0.61, 0.7), material=kit.decal("decal_pixel_glyph.png", 1.0))
    b = kit.piece("barrel_0_6")
    b.cyl(0.30, 0.88, loc=(0, 0, 0.44), segments=14, material="ConcreteStain")
    for z in (0.24, 0.64):
        b.cyl(0.315, 0.06, loc=(0, 0, z), segments=14, material="Rebar")
    return p


def lights():
    p = kit.piece("light_caged")
    p.box((0.4, 0.4, 0.14), loc=(0, 0, 0.07), material="SteelDark", bevel=0.006)
    p.box((0.34, 0.34, 0.05), loc=(0, 0, 0.0), material="StripCool", bevel=0.0)
    for i in range(4):
        p.bar((-0.16 + i * 0.107, -0.16, -0.08), (-0.16 + i * 0.107, 0.16, -0.08), 0.012,
              material="Steel")
    t = kit.piece("light_ceiling_tube")
    t.box((1.5, 0.24, 0.10), loc=(0, 0, 0.05), material="SteelDark", bevel=0.006)
    t.box((1.36, 0.14, 0.03), loc=(0, 0, 0.0), material="StripCool", bevel=0.0)
    e = kit.piece("light_emergency")
    e.box((0.32, 0.16, 0.18), loc=(0, 0, 0.09), material="Graphite", bevel=0.006)
    e.box((0.26, 0.04, 0.10), loc=(0, -0.08, 0.09), material="StripRed", bevel=0.0)
    return p


def build():
    slab("slab_6x6")
    slab("slab_6x6_hazard", hazard_edge=True)
    slab_broken()
    slab("slab_6x3", d=3.0)
    column()
    wall("wall_6x3_3")
    wall("wall_6x3_3_damaged", damaged=True)
    window_wall()
    window_wall(lit=True)
    door_set()
    stairs()
    landing()
    shaft()
    joist()
    parapet("parapet_6m")
    parapet_corner()
    roof_plant_room()
    roof_ac()
    roof_tank()
    balcony()
    ledge()
    rail()
    debris()
    cover("cover_low", 1.0)
    cover("cover_high", 1.6)
    dressing()
    lights()
    roof = kit.piece("roof_slab_6x6")
    roof.box((BAY, BAY, SLAB), loc=(0, 0, -SLAB / 2), material="ConcreteStain", bevel=0.02)
    for i in range(3):
        roof.box((BAY - 0.4, 0.2, 0.14), loc=(0, -1.6 + i * 1.6, -SLAB - 0.07),
                 material="ConcreteDark", bevel=0.006)


if __name__ == "__main__":
    build()
    K.run(kit, os.path.join(K.ROOT, "game", "assets", "environment", "structures", "derelict_tower",
                            "derelict_tower_kit.glb"),
          os.path.join(K.HERE, "derelict_tower_kit.blend"))
