"""Build the DROP tall-facility kit: the Wardens' inhabited industrial-futurist towers.

Khai's brief: "tall facility buildings ... with doors and areas I can enter". This is the faction's
own architecture, so it is the clean counterpart to the derelict tower: server halls, control
rooms, vertical shafts, observation decks, external service gantries and big antechamber doorways
with clearance readers. It carries the Wardens' stencils and clearance markers, drawn as decals.

Grid: BAY = 6.0 m, LEVEL = 4.5 m floor to floor, slab 0.3 m, wall height 4.2 m. Pieces stand on
the floor line; walls span the bay edge with their thickness in Y. Door leaves hinge at the piece
origin and extend along +X. Luminaires (`light_*`) and powered panels (`reader_*`) are dynamic.

    blender -b --factory-startup -P art/blender/environment/structures/build_facility_tower_kit.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import kitlib as K

BAY = 6.0
LEVEL = 4.5
SLAB = 0.30
WALL_H = LEVEL - SLAB
WALL_T = 0.25

PALETTE = {
    "Hull": ("#D9DCD6", 0.55, 0.05),
    "HullDark": ("#B9BEB8", 0.58, 0.05),
    "Concrete": ("#6B7177", 0.72, 0.00),
    "Floor": ("#2A2E33", 0.45, 0.20),
    "FloorLight": ("#4A5057", 0.50, 0.15),
    "Graphite": ("#1C1E21", 0.35, 0.30),
    "Steel": ("#8E9499", 0.40, 1.00),
    "SteelDark": ("#34383D", 0.45, 0.90),
    "Cobalt": ("#1E35C8", 0.50, 0.00),
    "Teal": ("#35D5D1", 0.50, 0.00),
    "Orange": ("#FF6A1A", 0.45, 0.05),
    "Hazard": ("#FFD21F", 0.45, 0.05),
    "Glass": ("#8DC1EC", 0.06, 0.10),
    "Void": ("#0A0B0D", 0.30, 0.00),
    "StripCool": ("#E8F4F8", 0.40, 0.00),
    "StripCyan": ("#22E0D6", 0.40, 0.00),
    "StripAcid": ("#C8FF1E", 0.40, 0.00),
    "StripRed": ("#FF2A3D", 0.40, 0.00),
}
EMISSIVE = {"StripCool": 4.0, "StripCyan": 3.5, "StripAcid": 3.5, "StripRed": 3.5}

kit = K.Kit("facility", PALETTE, EMISSIVE)


def floor(name: str, material="Floor", accent=None, grate=False):
    p = kit.piece(name)
    p.box((BAY, BAY, SLAB), loc=(0, 0, -SLAB / 2), material=material, bevel=0.012)
    if grate:
        for i in range(7):
            p.box((BAY - 0.4, 0.05, 0.04), loc=(0, -BAY / 2 + 0.4 + i * (BAY - 0.8) / 6, 0.005),
                  material="SteelDark", bevel=0.002)
    else:
        # Panel grid: a colour change at every construction seam, never across one.
        for i in range(3):
            x = -BAY / 2 + BAY * (i + 1) / 4
            p.box((0.04, BAY - 0.2, 0.02), loc=(x, 0, 0.004), material="SteelDark", bevel=0.0)
        p.box((BAY - 0.2, 0.04, 0.02), loc=(0, 0, 0.004), material="SteelDark", bevel=0.0)
    if accent:
        p.box((BAY - 0.8, 0.5, 0.02), loc=(0, -BAY / 2 + 0.6, 0.012), material=accent,
              bevel=0.0)
        p.quad(1.2, 0.5, loc=(1.9, -BAY / 2 + 0.9, 0.022), rot=(0, 0, 0),
               material=kit.decal("decal_chevrons_acid.png", 1.2))
    return p


def ceiling(name: str, trough: bool = True):
    p = kit.piece(name)
    p.box((BAY, BAY, 0.2), loc=(0, 0, 0.1), material="Hull", bevel=0.012)
    for i in range(3):
        y = -BAY / 2 + BAY * (i + 1) / 4
        p.box((BAY - 0.4, 0.16, 0.10), loc=(0, y, 0.0), material="HullDark", bevel=0.004)
    if trough:
        p.box((BAY - 1.2, 0.5, 0.14), loc=(0, 0, -0.02), material="Void", bevel=0.006)
        for sx in (-1, 1):
            p.box((0.08, 0.5, 0.10), loc=(sx * (BAY - 1.2) / 2, 0, -0.03), material="SteelDark",
                  bevel=0.004)
    return p


def wall(name: str, feature: str = None, stencil: str = None):
    p = kit.piece(name)
    p.box((BAY, WALL_T, WALL_H), loc=(0, 0, WALL_H / 2), material="Hull", bevel=0.012)
    # Wainscot and cornice: the two seams that carry the colour change on a Wardens wall.
    p.box((BAY, WALL_T + 0.02, 0.9), loc=(0, 0, 0.45), material="HullDark", bevel=0.006)
    p.box((BAY, WALL_T + 0.02, 0.16), loc=(0, 0, WALL_H - 0.14), material="HullDark",
          bevel=0.004)
    # The Wardens' cobalt band: the one saturated block that survives a 40 m read in fog.
    p.band(BAY, 0.72, WALL_H - 1.30, "Cobalt", WALL_T)
    for i in range(3):
        x = -BAY / 2 + BAY * (i + 1) / 4
        p.box((0.04, WALL_T + 0.02, WALL_H - 1.05), loc=(x, 0, (WALL_H + 0.9) / 2),
              material="HullDark", bevel=0.0)
    if feature:
        p.box((BAY - 1.4, 0.05, WALL_H - 1.5), loc=(0, -WALL_T / 2 - 0.02, WALL_H / 2 - 0.2),
              material=feature, bevel=0.006)
        p.mark(2.6, 2.6, (1.3, 0.0, WALL_H / 2 + 0.1), kit.decal("decal_bay_07.png", 1.2),
               WALL_T + 0.05)
    if stencil:
        p.mark(4.4, 2.2, (-0.9, 0.0, WALL_H * 0.42), kit.decal(stencil, 1.2), WALL_T)
    p.box((BAY, WALL_T + 0.02, 0.12), loc=(0, 0, 0.06), material="SteelDark", bevel=0.004)
    return p


def antechamber():
    """The big doorway: 3.6 m clear, hazard jambs, a reader post and the Wardens stencil."""
    p = kit.piece("wall_antechamber_6x4")
    for sx in (-1, 1):
        p.box((1.2, WALL_T, WALL_H), loc=(sx * 2.4, 0, WALL_H / 2), material="Hull", bevel=0.012)
    p.box((2.8, WALL_T, WALL_H - 3.5), loc=(0, 0, 3.5 + (WALL_H - 3.5) / 2), material="Hull",
          bevel=0.012)
    for sx in (-1, 1):
        p.box((0.22, WALL_T + 0.10, 3.5), loc=(sx * 1.79, 0, 1.75), material="SteelDark",
              bevel=0.008)
        p.box((0.5, WALL_T + 0.06, 3.5), loc=(sx * 1.45, -0.02, 1.75), material="Hazard",
              bevel=0.006)
    p.box((3.9, WALL_T + 0.10, 0.24), loc=(0, 0, 3.52), material="SteelDark", bevel=0.008)
    p.box((3.6, 0.06, 0.10), loc=(0, -WALL_T / 2 - 0.03, 3.36), material="StripAcid", bevel=0.0)
    # Reader post on the jamb, and the WARDENS stencil over the aperture.
    p.box((0.16, 0.16, 1.5), loc=(2.05, -WALL_T / 2 - 0.28, 0.75), material="SteelDark",
          bevel=0.006)
    p.box((0.30, 0.30, 0.10), loc=(2.05, -WALL_T / 2 - 0.28, 1.54), material="Graphite",
          bevel=0.006)
    p.mark(2.4, 1.2, (-0.2, 0.0, 3.9), kit.decal("decal_wardens_stencil.png", 1.2), WALL_T)
    for sx in (-1, 1):
        p.mark(0.5, 0.7, (sx * 2.0, 0.0, 1.9), kit.decal("decal_clearance_c2.png", 1.1), WALL_T)
    return p


def door_leaf():
    p = kit.piece("door_leaf_facility")
    w, h = 3.4, 3.3
    with p.local((0, 0, 0)):
        p.box((w, 0.14, h), loc=(w / 2, 0, h / 2), material="Hull", bevel=0.008)
        p.box((w - 0.3, 0.16, 0.5), loc=(w / 2, 0, 0.35), material="SteelDark", bevel=0.006)
        p.box((w - 0.3, 0.16, 0.3), loc=(w / 2, 0, h - 0.3), material="SteelDark", bevel=0.006)
        p.box((0.3, 0.18, h - 0.9), loc=(w - 0.25, 0, h / 2), material="SteelDark", bevel=0.006)
        p.quad(w * 0.55, 0.5, loc=(w * 0.45, -0.081, h * 0.62),
               material=kit.decal("decal_wardens_stencil.png", 1.1))
        p.box((1.6, 0.1, 0.09), loc=(w / 2, -0.09, h * 0.42), material="StripAcid", bevel=0.0)
        p.box((0.16, 0.1, 0.5), loc=(w * 0.12, -0.09, h * 0.5), material="Hazard", bevel=0.004)
    return p


def column():
    p = kit.piece("column_4x4")
    p.box((0.8, 0.8, WALL_H), loc=(0, 0, WALL_H / 2), material="Hull", bevel=0.014)
    for z in (0.0, WALL_H - 0.3):
        p.box((1.0, 1.0, 0.3), loc=(0, 0, z + 0.15), material="SteelDark", bevel=0.008)
    p.box((0.86, 0.86, 0.6), loc=(0, 0, 1.5), material="Cobalt", bevel=0.006)
    p.quad(0.62, 0.62, loc=(0, -0.404, WALL_H * 0.6),
           material=kit.decal("decal_pixel_glyph.png", 1.0))
    return p


def beam():
    p = kit.piece("beam_6m")
    p.box((BAY, 0.4, 0.6), loc=(0, 0, 0.3), material="Hull", bevel=0.01)
    p.box((BAY, 0.44, 0.1), loc=(0, 0, 0.55), material="SteelDark", bevel=0.004)
    for i in range(4):
        x = -BAY / 2 + BAY * (i + 0.5) / 4
        p.box((0.16, 0.5, 0.16), loc=(x, 0, 0.62), material="Steel", bevel=0.006)
    return p


def server_rack():
    p = kit.piece("server_rack")
    p.box((1.2, 0.9, 2.2), loc=(0, 0, 1.1), material="Graphite", bevel=0.012)
    p.box((1.14, 0.06, 2.0), loc=(0, -0.46, 1.1), material="Void", bevel=0.004)
    for i in range(9):
        p.box((1.0, 0.05, 0.05), loc=(0, -0.49, 0.28 + i * 0.2), material="StripCyan",
              bevel=0.0)
    p.box((1.24, 0.94, 0.1), loc=(0, 0, 2.24), material="SteelDark", bevel=0.006)
    p.box((1.24, 0.94, 0.08), loc=(0, 0, 0.04), material="SteelDark", bevel=0.006)
    p.quad(0.9, 0.25, loc=(0, -0.53, 2.02), material=kit.decal("decal_server_code.png", 1.1))
    return p


def server_pod():
    p = kit.piece("server_pod")
    p.box((2.6, 2.6, 0.12), loc=(0, 0, 0.06), material="SteelDark", bevel=0.006)
    for sx in (-1, 1):
        p.box((0.25, 2.6, 2.6), loc=(sx * 1.18, 0, 1.36), material="Hull", bevel=0.012)
    for sy in (-1, 1):
        p.box((2.6, 0.25, 2.6), loc=(0, sy * 1.18, 1.36), material="Hull", bevel=0.012)
    p.box((2.6, 2.6, 0.2), loc=(0, 0, 2.76), material="SteelDark", bevel=0.008)
    p.box((2.1, 2.1, 2.4), loc=(0, 0, 1.32), material="Graphite", bevel=0.008)
    for i in range(6):
        p.box((0.06, 2.1, 0.06), loc=(-1.0 + i * 0.4, 0, 2.5), material="StripCyan", bevel=0.0)
    for sy in (-1, 1):
        p.quad(1.4, 0.5, loc=(0, sy * 1.32, 2.2), rot=(0, 0, 0 if sy < 0 else math.pi),
               material=kit.decal("decal_server_code.png", 1.1))
    return p


def console():
    p = kit.piece("control_console_wide")
    p.box((3.2, 0.9, 0.12), loc=(0, 0, 1.15), material="Graphite", bevel=0.008)
    for sx in (-1, 1):
        p.box((0.14, 0.8, 1.1), loc=(sx * 1.53, 0, 0.55), material="SteelDark", bevel=0.006)
    p.box((3.0, 0.86, 0.14), loc=(0, 0, 0.95), material="Hull", bevel=0.006)
    for i in range(3):
        p.box((0.9, 0.05, 0.5), loc=(-0.98 + i * 0.98, -0.44, 1.45), rot=(0.3, 0, 0),
              material="Void", bevel=0.004)
        p.box((0.82, 0.02, 0.42), loc=(-0.98 + i * 0.98, -0.47, 1.45), rot=(0.3, 0, 0),
              material="StripCyan" if i != 2 else "StripRed", bevel=0.0)
    for i in range(10):
        p.box((0.1, 0.1, 0.03), loc=(-1.1 + i * 0.24, 0.2, 1.2), material="Hazard", bevel=0.002)
    p.quad(1.0, 0.28, loc=(-1.0, -0.48, 1.02), rot=(0.3, 0, 0),
           material=kit.decal("decal_server_code.png", 1.0))
    return p


def shaft():
    p = kit.piece("shaft_wall_6x4")
    p.box((BAY, WALL_T, WALL_H), loc=(0, 0, WALL_H / 2), material="Hull", bevel=0.012)
    p.box((BAY - 1.0, WALL_T + 0.04, 2.6), loc=(0, 0, 1.9), material="Void", bevel=0.008)
    for i in range(4):
        p.box((BAY - 1.4, 0.08, 0.08), loc=(0, -WALL_T / 2 - 0.04, 0.9 + i * 0.7),
              material="SteelDark", bevel=0.004)
    p.box((BAY - 0.9, WALL_T + 0.06, 0.2), loc=(0, 0, 3.3), material="SteelDark", bevel=0.006)
    p.quad(1.6, 0.4, loc=(0, -WALL_T / 2 - 0.06, 3.75), material=kit.decal("decal_hazard_band.png", 1.0))
    ladder = kit.piece("shaft_ladder_4m5")
    ladder.ladder(WALL_H, width=0.55, cage=True, material="Steel", rung_material="SteelDark")
    platform = kit.piece("shaft_platform_6x6")
    platform.box((BAY, BAY, SLAB), loc=(0, 0, -SLAB / 2), material="Floor", bevel=0.012)
    platform.box((BAY - 2.6, BAY - 2.6, 0.06), loc=(0, 0, 0.02), material="Void", bevel=0.004)
    for sx in (-1, 1):
        platform.rail(BAY, loc=(0, sx * (BAY / 2 - 0.2), 0.05), height=1.05, material="Steel",
                      post_material="SteelDark", spacing=2.0)
    return p


def observation_deck():
    p = kit.piece("observation_deck_6x6")
    p.box((BAY, BAY, SLAB), loc=(0, 0, -SLAB / 2), material="Floor", bevel=0.012)
    # A full-width window band with mullions, on the north face.
    p.box((BAY, WALL_T, 1.1), loc=(0, BAY / 2 - WALL_T / 2, 0.55), material="Hull", bevel=0.01)
    p.box((BAY, WALL_T, 0.7), loc=(0, BAY / 2 - WALL_T / 2, WALL_H - 0.35), material="Hull",
          bevel=0.01)
    for sx in (-1, 1):
        p.box((0.6, WALL_T, WALL_H), loc=(sx * (BAY / 2 - 0.3), BAY / 2 - WALL_T / 2, WALL_H / 2),
              material="Hull", bevel=0.01)
    p.box((BAY - 1.2, 0.06, WALL_H - 1.8), loc=(0, BAY / 2 - WALL_T / 2, 1.1 + (WALL_H - 1.8) / 2),
          material="Glass", bevel=0.004)
    for i in range(4):
        p.box((0.08, 0.16, WALL_H - 1.7),
              loc=(-BAY / 2 + 0.6 + i * (BAY - 1.2) / 3, BAY / 2 - WALL_T / 2,
                   1.1 + (WALL_H - 1.8) / 2), material="SteelDark", bevel=0.004)
    p.rail(BAY - 1.4, loc=(0, BAY / 2 - 0.7, 0.0), height=1.05, material="Steel",
           post_material="SteelDark", spacing=2.0)
    p.quad(1.4, 0.4, loc=(1.9, BAY / 2 - WALL_T - 0.007, 1.5),
           material=kit.decal("decal_bay_07.png", 1.0))
    return p


def gantry():
    p = kit.piece("gantry_6m")
    p.grating(BAY, 1.6, thickness=0.08, material="Floor", frame_material="SteelDark", bars=14)
    for sy in (-1, 1):
        p.rail(BAY, loc=(0, sy * 0.75, 0.02), height=1.1, material="Steel",
               post_material="SteelDark", spacing=2.0)
        p.box((BAY, 0.12, 0.34), loc=(0, sy * 0.82, -0.2), material="SteelDark", bevel=0.008)
        for i in range(3):
            x = -BAY / 2 + BAY * (i + 0.5) / 3
            p.box((0.16, 0.16, 0.6), loc=(x, sy * 0.82, -0.5), material="Steel", bevel=0.006)
    p.quad(1.6, 0.3, loc=(0, 0.82, 0.4), rot=(0, 0, 0),
           material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def gantry_stair():
    p = kit.piece("gantry_stair_4m5")
    p.stairs(1.4, 0.25, 0.36, 18, material="Floor", stringer_material="SteelDark")
    run, rise = 0.36 * 18, 0.25 * 18
    for sx in (-1, 1):
        for frac in (0.0, 0.33, 0.66, 1.0):
            p.box((0.08, 0.08, 1.05), loc=(sx * 0.72, run * frac, rise * frac + 0.52),
                  material="SteelDark", bevel=0.006)
        p.bar((sx * 0.72, 0, 1.05), (sx * 0.72, run, rise + 1.05), 0.07, material="Steel",
              square=True)
        p.bar((sx * 0.72, 0, 0.55), (sx * 0.72, run, rise + 0.55), 0.05, material="Steel",
              square=True)
    return p


def duct():
    p = kit.piece("duct_6m")
    p.box((BAY, 1.0, 0.9), loc=(0, 0, 0.45), material="HullDark", bevel=0.012)
    for i in range(4):
        p.box((0.1, 1.04, 0.94), loc=(-BAY / 2 + 0.8 + i * 1.4, 0, 0.45), material="SteelDark",
              bevel=0.006)
    p.cyl(0.3, 0.5, loc=(1.2, 0, 0.95), segments=14, material="SteelDark")
    p.quad(2.2, 0.4, loc=(0, -0.51, 0.45), material=kit.decal("decal_chevrons_acid.png", 1.0))
    return p


def conduit():
    p = kit.piece("conduit_6m")
    p.box((BAY, 0.10, 0.30), loc=(0, 0, 0.15), material="SteelDark", bevel=0.006)
    for i in range(3):
        p.pipe((-BAY / 2, -0.12 + i * 0.12, 0.3 + i * 0.02), (BAY / 2, -0.12 + i * 0.12,
                                                              0.3 + i * 0.02), 0.045,
               material="Steel", flange_material="SteelDark", flanges=2, segments=8)
    for i in range(3):
        x = -BAY / 2 + 1.0 + i * 1.9
        p.box((0.14, 0.18, 0.5), loc=(x, -0.06, 0.25), material="Steel", bevel=0.006)
    p.quad(1.0, 0.3, loc=(0.4, -0.06, 0.34), material=kit.decal("decal_pixel_glyph.png", 1.0))
    return p


def reader():
    """A clearance reader panel: `reader_` so the builder keeps it addressable at runtime."""
    p = kit.piece("reader_clearance")
    p.box((0.34, 0.12, 0.55), loc=(0, 0, 0.275), material="Graphite", bevel=0.008)
    p.box((0.26, 0.03, 0.16), loc=(0, -0.075, 0.40), material="StripRed", bevel=0.0)
    p.box((0.20, 0.02, 0.05), loc=(0, -0.07, 0.18), material="StripAcid", bevel=0.0)
    p.quad(0.3, 0.3, loc=(0, -0.071, 0.30), material=kit.decal("decal_clearance_c2.png", 1.2))
    return p


def terminal():
    p = kit.piece("terminal_6m")
    p.box((0.9, 0.6, 1.4), loc=(0, 0, 0.7), material="Hull", bevel=0.012)
    p.box((0.7, 0.05, 0.7), loc=(0, -0.31, 1.0), rot=(0.15, 0, 0), material="Void", bevel=0.004)
    p.box((0.62, 0.02, 0.6), loc=(0, -0.34, 1.0), rot=(0.15, 0, 0), material="StripCyan",
          bevel=0.0)
    p.box((0.9, 0.62, 0.1), loc=(0, 0, 1.44), material="SteelDark", bevel=0.006)
    p.quad(0.6, 0.2, loc=(0, -0.31, 0.42), material=kit.decal("decal_clearance_c2.png", 1.0))
    return p


def cover(name: str, height: float):
    p = kit.piece(name)
    p.box((3.0, 0.9, height - 0.16), loc=(0, 0, (height - 0.16) / 2), material="Hull",
          bevel=0.012)
    p.box((3.04, 0.94, 0.16), loc=(0, 0, height - 0.08), material="SteelDark", bevel=0.006)
    p.box((1.0, 0.06, 0.3), loc=(0, -0.47, height * 0.45), material="Cobalt", bevel=0.004)
    p.quad(1.4, 0.28, loc=(0, -0.456, height * 0.75),
           material=kit.decal("decal_wardens_stencil.png", 1.0))
    return p


def dressing():
    p = kit.piece("crate_1_2")
    p.box((1.2, 1.2, 1.2), loc=(0, 0, 0.6), material="Hull", bevel=0.01)
    p.box((1.22, 0.1, 0.1), loc=(0, 0, 0.16), material="SteelDark", bevel=0.004)
    p.box((0.5, 0.04, 0.2), loc=(0, -0.61, 0.82), material="Cobalt", bevel=0.004)
    p.quad(0.7, 0.35, loc=(0, -0.611, 0.6), material=kit.decal("decal_pixel_glyph.png", 1.0))
    b = kit.piece("barrel_0_6")
    b.cyl(0.30, 0.88, loc=(0, 0, 0.44), segments=14, material="HullDark")
    for z in (0.24, 0.64):
        b.cyl(0.315, 0.06, loc=(0, 0, z), segments=14, material="Teal")
    return p


def rail():
    p = kit.piece("rail_6m")
    p.rail(BAY, height=1.1, material="Steel", post_material="SteelDark", spacing=2.0)
    return p


def lights():
    s = kit.piece("light_strip_6m")
    s.box((BAY - 0.6, 0.24, 0.12), loc=(0, 0, 0.06), material="SteelDark", bevel=0.006)
    s.box((BAY - 0.8, 0.14, 0.04), loc=(0, 0, 0.0), material="StripCool", bevel=0.0)
    d = kit.piece("light_downlight")
    d.box((0.5, 0.5, 0.16), loc=(0, 0, 0.08), material="SteelDark", bevel=0.006)
    d.box((0.4, 0.4, 0.04), loc=(0, 0, -0.01), material="StripCool", bevel=0.0)
    d.cyl(0.1, 0.3, loc=(0, 0, 0.28), segments=8, material="SteelDark")
    e = kit.piece("light_emergency")
    e.box((0.34, 0.18, 0.2), loc=(0, 0, 0.1), material="Hull", bevel=0.006)
    e.box((0.28, 0.04, 0.12), loc=(0, -0.09, 0.1), material="StripRed", bevel=0.0)
    e.quad(0.3, 0.14, loc=(0, -0.091, 0.1), material=kit.decal("decal_chevrons_acid.png", 1.0))
    return s


def build():
    floor("floor_6x6")
    floor("floor_6x6_cobalt", material="Floor", accent="Cobalt")
    floor("floor_6x6_grated", grate=True, accent="Teal")
    ceiling("ceiling_6x6")
    ceiling("ceiling_6x6_plain", trough=False)
    wall("wall_6x4")
    wall("wall_6x4_cobalt", feature="Cobalt")
    wall("wall_6x4_teal", feature="Teal")
    wall("wall_6x4_wardens", stencil="decal_wardens_stencil.png")
    antechamber()
    door_leaf()
    column()
    beam()
    server_rack()
    server_pod()
    console()
    shaft()
    observation_deck()
    gantry()
    gantry_stair()
    duct()
    conduit()
    reader()
    terminal()
    cover("cov_low", 1.0)
    cover("cov_high", 1.6)
    dressing()
    rail()
    lights()


if __name__ == "__main__":
    build()
    K.run(kit, os.path.join(K.ROOT, "game", "assets", "environment", "structures",
                            "facility_tower", "facility_tower_kit.glb"),
          os.path.join(K.HERE, "facility_tower_kit.blend"))
