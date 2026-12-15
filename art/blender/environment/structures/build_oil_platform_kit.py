"""Build the DROP oil platform kit: a 4 m deck grid on steel lattice, rusted and salt-worn.

Khai's brief: "oil platforms ... with doors and areas I can enter, with the same design language,
put electricity sparks, inside". So the kit is a real place, not a shell: deck modules that carry
plant, cabin modules that stack into a pump control room and crew quarters, a caged-ladder spine so
every deck is reachable, and a superstructure whose doors open.

Grid: DECK = 4.0 m plan module, LEVEL = 3.6 m deck to deck, deck plate top at the piece origin.
Wall modules span the module edge with their origin at the floor line and their thickness in Y.
Door leaves are hinged at the piece origin and extend along +X (see kitlib conventions).

    blender -b --factory-startup -P art/blender/environment/structures/build_oil_platform_kit.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import kitlib as K

DECK = 4.0
LEVEL = 3.6
CABIN_H = 2.9
WALL_T = 0.12

PALETTE = {
    "Deck": ("#6E4B36", 0.62, 0.55),
    "DeckGrate": ("#3F3A33", 0.70, 0.65),
    "Steel": ("#8E9499", 0.40, 1.00),
    "SteelDark": ("#4A4E52", 0.45, 0.90),
    "Hull": ("#C9CCC4", 0.55, 0.10),
    "Cabin": ("#A9B0AA", 0.50, 0.10),
    "CabinDark": ("#5D6663", 0.55, 0.10),
    "Hazard": ("#FFD21F", 0.45, 0.05),
    "Orange": ("#FF6A1A", 0.45, 0.05),
    "Graphite": ("#1C1E21", 0.35, 0.30),
    "Rust": ("#A86030", 0.65, 0.35),
    "RustDark": ("#6B3E22", 0.70, 0.30),
    "Void": ("#0A0B0D", 0.30, 0.00),
    "Glass": ("#1B2A31", 0.08, 0.20),
    "StripCool": ("#E8F4F8", 0.40, 0.00),
    "StripRed": ("#FF2A3D", 0.40, 0.00),
    "StripAcid": ("#C8FF1E", 0.40, 0.00),
    "StripCyan": ("#22E0D6", 0.40, 0.00),
}
EMISSIVE = {"StripCool": 4.0, "StripRed": 3.5, "StripAcid": 3.5, "StripCyan": 3.5}

kit = K.Kit("oil", PALETTE, EMISSIVE)


# --- decks ---------------------------------------------------------------------------------------

def deck_module(name: str, grate=False, hazard=False, hatch=False):
    p = kit.piece(name)
    mat = "DeckGrate" if grate else "Deck"
    if grate:
        p.grating(DECK, DECK, thickness=0.075, material="Steel", frame_material="DeckGrate", bars=9)
        p.box((DECK, DECK, 0.16), loc=(0, 0, -0.16), material="RustDark", bevel=0.01)
    else:
        p.box((DECK, DECK, 0.26), loc=(0, 0, -0.13), material=mat, bevel=0.012)
        # Plate pattern: raised tread strips, so the surface reads wet and walked-on.
        for i in range(6):
            y = -DECK / 2 + DECK * (i + 0.5) / 6
            p.box((DECK - 0.24, 0.10, 0.02), loc=(0, y, 0.005), material="RustDark", bevel=0.004)
    if hatch:
        p.box((1.30, 1.30, 0.05), loc=(0.9, 0.9, 0.02), material="SteelDark", bevel=0.008)
        p.quad(0.9, 0.55, loc=(0.9, 1.271, 0.05), rot=(0, 0, 0),
               material=kit.decal("decal_hazard_band_rust.png", 1.0))
    # Underside frame: two girders and two beam lines per module, the lattice starts here.
    for sx in (-1, 1):
        p.box((DECK, 0.22, 0.42), loc=(0, sx * (DECK / 2 - 0.18), -0.55), material="SteelDark",
              bevel=0.01)
        p.box((0.16, DECK, 0.30), loc=(sx * (DECK / 2 - 0.14), 0, -0.62), material="Rust",
              bevel=0.008)
    for sx in (-1, 1):
        p.box((0.24, 0.24, 0.30), loc=(sx * (DECK / 2 - 0.2), 0, -0.30), material="Steel", bevel=0.006)
    if hazard:
        p.quad(DECK - 0.1, 0.16, loc=(0, -DECK / 2 + 0.02, 0.3), rot=(0, 0, 0),
               material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def lattice_column(name: str, height: float, taper: float = 0.0):
    """A four-angle lattice column with X bracing on every face, origin at the base."""
    p = kit.piece(name)
    half_b = 0.55
    half_t = 0.55 - taper
    for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        p.bar((sx * half_b, sy * half_b, 0), (sx * half_t, sy * half_t, height), 0.13,
              material="Steel", square=True)
    bands = max(1, int(round(height / 1.2)))
    for b in range(bands):
        z0 = height * b / bands
        z1 = height * (b + 1) / bands
        h0 = half_b + (half_t - half_b) * (b / bands)
        h1 = half_b + (half_t - half_b) * ((b + 1) / bands)
        for face in range(4):
            a0 = math.pi * 0.5 * face
            a1 = a0 + math.pi * 0.5
            c0 = (math.cos(a0) * h0, math.sin(a0) * h0, z0)
            d0 = (math.cos(a1) * h0, math.sin(a1) * h0, z0)
            c1 = (math.cos(a0) * h1, math.sin(a1) * h1, z1)
            d1 = (math.cos(a1) * h1, math.sin(a1) * h1, z1)
            p.bar(c0, d1, 0.07, material="Rust", square=True)
            p.bar(d0, c1, 0.07, material="Rust", square=True)
            p.bar(c1, d1, 0.09, material="SteelDark", square=True)
    p.box((half_b * 2 + 0.3, half_b * 2 + 0.3, 0.08), loc=(0, 0, 0.04), material="RustDark",
          bevel=0.008)
    return p


def lattice_frame():
    """The truss band under a deck module, closing the corner columns into a box."""
    p = kit.piece("lattice_frame_4x4")
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box((0.16, 0.16, 0.9), loc=(sx * 1.85, sy * 1.85, -0.55), material="Steel", bevel=0.006)
    for sy in (-1, 1):
        p.box((DECK, 0.12, 0.12), loc=(0, sy * 1.85, -0.95), material="SteelDark", bevel=0.006)
        p.box((DECK, 0.12, 0.12), loc=(0, sy * 1.85, -0.18), material="SteelDark", bevel=0.006)
        for i in range(4):
            x0 = -DECK / 2 + DECK * i / 4
            x1 = x0 + DECK / 4
            p.bar((x0, sy * 1.85, -0.95), (x1, sy * 1.85, -0.18), 0.06, material="Rust", square=True)
            p.bar((x1, sy * 1.85, -0.95), (x0, sy * 1.85, -0.18), 0.06, material="Rust", square=True)
    for sx in (-1, 1):
        p.box((0.12, DECK, 0.12), loc=(sx * 1.85, 0, -0.95), material="SteelDark", bevel=0.006)
        for i in range(4):
            y0 = -DECK / 2 + DECK * i / 4
            y1 = y0 + DECK / 4
            p.bar((sx * 1.85, y0, -0.95), (sx * 1.85, y1, -0.18), 0.06, material="Rust", square=True)
    return p


# --- cabin modules -------------------------------------------------------------------------------

def cabin_wall(name: str, window: bool = False, door: bool = False, material="Cabin"):
    p = kit.piece(name)
    if door:
        # Two stiles and a head: a 1.05 x 2.15 m opening with a steel frame and a reader plate.
        for sx in (-1, 1):
            p.box((0.55, WALL_T, CABIN_H), loc=(sx * 1.72, 0, CABIN_H / 2), material=material,
                  bevel=0.008)
        p.box((2.85, WALL_T, CABIN_H - 2.15), loc=(0, 0, 2.15 + (CABIN_H - 2.15) / 2),
              material=material, bevel=0.008)
        p.box((1.25, WALL_T + 0.10, 0.10), loc=(0, 0, 2.20), material="SteelDark", bevel=0.006)
        for sx in (-1, 1):
            p.box((0.10, WALL_T + 0.10, 2.20), loc=(sx * 0.62, 0, 1.10), material="SteelDark",
                  bevel=0.006)
        p.box((0.26, 0.05, 0.34), loc=(0.92, -WALL_T / 2 - 0.03, 1.35), material="Graphite",
              bevel=0.006)
        p.box((0.20, 0.02, 0.10), loc=(0.92, -WALL_T / 2 - 0.06, 1.42), material="StripRed",
              bevel=0.004)
        p.mark(1.3, 0.44, (0.0, 0.0, 2.30), kit.decal("decal_pump_02.png", 1.2), WALL_T)
    elif window:
        p.box((DECK, WALL_T, 0.85), loc=(0, 0, 0.425), material=material, bevel=0.008)
        p.box((DECK, WALL_T, CABIN_H - 2.05), loc=(0, 0, 2.05 + (CABIN_H - 2.05) / 2),
              material=material, bevel=0.008)
        for sx in (-1, 1):
            p.box((0.55, WALL_T, 1.20), loc=(sx * 1.72, 0, 1.45), material=material, bevel=0.008)
        p.box((3.0, 0.06, 1.20), loc=(0, 0, 1.45), material="Glass", bevel=0.004)
        p.band(DECK - 0.02, 0.42, 0.30, "Orange", WALL_T)
        p.band(DECK - 0.02, 0.34, 2.08, "Hazard", WALL_T, proud=0.05)
        for sx in (-1, 1):
            p.box((0.07, WALL_T + 0.04, 1.24), loc=(sx * 0.72, 0, 1.45), material="SteelDark",
                  bevel=0.004)
        p.box((0.07, WALL_T + 0.04, 1.24), loc=(0, 0, 1.45), material="SteelDark", bevel=0.004)
    else:
        p.box((DECK, WALL_T, CABIN_H), loc=(0, 0, CABIN_H / 2), material=material, bevel=0.008)
        # Panel seams and a safety band at knee height: colour changes at a construction seam.
        p.box((DECK - 0.1, WALL_T + 0.03, 0.06), loc=(0, 0, 0.95), material="CabinDark",
              bevel=0.004)
        p.box((0.05, WALL_T + 0.03, CABIN_H), loc=(0, 0, CABIN_H / 2), material="CabinDark",
              bevel=0.004)
        # The platform's colour language at distance: a hazard-orange band between two rust
        # seams, over a yellow kick line, so a cabin reads as a painted unit from the deck edge.
        p.band(DECK - 0.02, 0.86, 0.96, "Orange", WALL_T)
        p.band(DECK - 0.02, 0.14, 0.20, "Hazard", WALL_T, proud=0.05)
        p.mark(2.4, 0.30, (0.0, 0.0, 1.86), kit.decal("decal_seal_band_rust.png", 1.0), WALL_T)
        p.mark(0.7, 0.7, (1.55, 0.0, 1.98), kit.decal("decal_pixel_glyph.png", 1.0), WALL_T)
    p.box((DECK, WALL_T + 0.04, 0.10), loc=(0, 0, 0.05), material="RustDark", bevel=0.006)
    return p


def cabin_roof():
    p = kit.piece("cabin_roof_4x4")
    p.box((DECK, DECK, 0.16), loc=(0, 0, 0.08), material="Hull", bevel=0.01)
    for i in range(5):
        p.box((DECK, 0.09, 0.10), loc=(0, -DECK / 2 + DECK * (i + 0.5) / 5, 0.20),
              material="CabinDark", bevel=0.004)
    for sy in (-1, 1):
        p.box((DECK, 0.14, 0.22), loc=(0, sy * (DECK / 2 - 0.07), 0.27), material="Hull",
              bevel=0.006)
    p.box((0.9, 0.7, 0.34), loc=(1.2, -1.2, 0.33), material="SteelDark", bevel=0.01)
    p.cyl(0.28, 0.2, loc=(1.2, -1.2, 0.58), segments=14, material="Graphite")
    p.cyl(1.05, 1.05, loc=(-1.0, 1.0, 0.62), segments=18, material="Rust", radius_top=0.92)
    for i in range(3):
        p.box((1.2, 1.2, 0.04), loc=(0.2, 0.4, 0.17 + i * 0.02), material="Hull", bevel=0.004)
    return p


def cabin_ceiling():
    p = kit.piece("ceiling_cabin_4x4")
    p.box((DECK, DECK, 0.10), loc=(0, 0, 0.05), material="Hull", bevel=0.008)
    for i in range(4):
        p.box((DECK - 0.3, 0.10, 0.12), loc=(0, -DECK / 2 + DECK * (i + 0.5) / 4, -0.03),
              material="CabinDark", bevel=0.004)
    return p


def cabin_floor():
    p = kit.piece("floor_cabin_4x4")
    p.box((DECK - 0.3, DECK - 0.3, 0.06), loc=(0, 0, 0.03), material="DeckGrate", bevel=0.006)
    for i in range(6):
        p.box((0.05, DECK - 0.4, 0.01), loc=(-1.5 + i * 0.6, 0, 0.062), material="Steel",
              bevel=0.002)
    return p


def door_leaf(name: str, width=1.05, height=2.12, thick=0.05, material="Hull"):
    p = kit.piece(name)
    with p.local((0, 0, 0)):
        p.box((width, thick, height), loc=(width / 2, 0, height / 2), material=material,
              bevel=0.006)
        p.box((0.05, thick + 0.02, height - 0.12), loc=(width - 0.06, 0, height / 2),
              material="SteelDark", bevel=0.004)
        p.box((width - 0.12, thick + 0.02, 0.05), loc=(width / 2, 0, height * 0.62),
              material="SteelDark", bevel=0.004)
        p.box((0.10, 0.05, 0.10), loc=(width - 0.16, -thick / 2 - 0.04, 1.02),
              material="Steel", bevel=0.004)
        p.quad(width * 0.6, 0.2, loc=(width / 2, -thick / 2 - 0.007, 1.35),
               material=kit.decal("decal_hazard_band_rust.png", 1.0))
    return p


# --- pipework ------------------------------------------------------------------------------------

def pipe_run():
    p = kit.piece("pipe_run_4m")
    specs = ((0.30, -1.1, 0.9, "Steel"), (0.20, 0.0, 1.35, "Rust"), (0.13, 1.1, 0.62, "SteelDark"))
    for radius, y, z, mat in specs:
        p.pipe((-DECK / 2, y, z), (DECK / 2, y, z), radius, material=mat, flange_material="SteelDark",
               flanges=2, segments=14)
        for sx in (-1, 1):
            p.box((0.16, 0.24, 0.30), loc=(sx * 1.5, y, z - radius - 0.2), material="SteelDark",
                  bevel=0.006)
    p.box((DECK, 0.12, 0.10), loc=(0, -1.35, 0.6), material="SteelDark", bevel=0.004)
    p.cyl(0.34, 0.06, loc=(-1.35, 0.0, 1.35), rot=(math.pi / 2, 0, 0), segments=16,
          material="Orange")
    for i in range(6):
        a = i * math.pi / 3
        p.bar((-1.35, 0.0, 1.35), (-1.35 + math.cos(a) * 0.3, 0.05, 1.35 + math.sin(a) * 0.3),
              0.025, material="Orange")
    return p


def pipe_riser():
    p = kit.piece("pipe_riser_3m6")
    p.pipe((0, 0, 0), (0, 0, LEVEL), 0.24, material="Steel", flange_material="SteelDark",
           flanges=3, segments=14)
    for z in (0.6, 1.8, 3.0):
        p.box((0.5, 0.5, 0.08), loc=(0, 0, z), material="RustDark", bevel=0.004)
    p.cyl(0.36, 0.07, loc=(0.24, 0, 2.4), rot=(0, math.pi / 2, 0), segments=14,
          material="Hazard")
    return p


# --- circulation ---------------------------------------------------------------------------------

def ladder_caged():
    p = kit.piece("ladder_caged_3m6")
    p.ladder(LEVEL, loc=(0, 0, 0), width=0.55, cage=True, material="Steel",
             rung_material="SteelDark")
    p.box((1.0, 0.10, 0.10), loc=(0, -0.42, LEVEL + 0.85), material="Steel", bevel=0.004)
    return p


def catwalk():
    p = kit.piece("catwalk_4m")
    p.grating(DECK, 1.2, thickness=0.06, material="DeckGrate", frame_material="SteelDark", bars=10)
    for sy in (-1, 1):
        p.rail(DECK, loc=(0, sy * 0.55, 0.02), height=1.05,
               material="Steel", post_material="SteelDark", spacing=1.6)
        p.box((DECK, 0.10, 0.18), loc=(0, sy * 0.62, -0.08), material="SteelDark", bevel=0.006)
    return p


def gangway():
    p = kit.piece("gangway_6m")
    length = 6.0
    p.grating(length, 1.6, thickness=0.07, material="DeckGrate", frame_material="SteelDark",
              bars=14)
    for sy in (-1, 1):
        p.rail(length, loc=(0, sy * 0.75, 0.02), height=1.10,
               material="Steel", post_material="SteelDark", spacing=2.0)
        p.box((length, 0.14, 0.34), loc=(0, sy * 0.82, -0.18), material="Rust", bevel=0.01)
        for i in range(4):
            x0 = -length / 2 + length * i / 4
            x1 = x0 + length / 4
            p.bar((x0, sy * 0.82, -0.35), (x1, sy * 0.82, -0.02), 0.06, material="RustDark",
                  square=True)
            p.bar((x1, sy * 0.82, -0.35), (x0, sy * 0.82, -0.02), 0.06, material="RustDark",
                  square=True)
    return p


def rail():
    p = kit.piece("rail_4m")
    p.rail(DECK, height=1.10, material="Steel", post_material="SteelDark", spacing=2.0)
    return p


def stairs_deck():
    p = kit.piece("stairs_3m6")
    p.stairs(1.2, 0.25, 0.40, 14, material="DeckGrate", stringer_material="SteelDark")
    run, rise = 0.40 * 14, 0.25 * 14
    for sx in (-1, 1):
        for frac in (0.0, 0.5, 1.0):
            p.box((0.07, 0.07, 1.05), loc=(sx * 0.62, run * frac, rise * frac + 0.52),
                  material="SteelDark", bevel=0.006)
        p.bar((sx * 0.62, 0, 1.05), (sx * 0.62, run, rise + 1.05), 0.07, material="Steel",
              square=True)
        p.bar((sx * 0.62, 0, 0.55), (sx * 0.62, run, rise + 0.55), 0.055, material="Steel",
              square=True)
    return p


# --- plant ---------------------------------------------------------------------------------------

def pump_jack():
    """The platform's silhouette piece: walking beam, horsehead and crank, 3.6 m long."""
    p = kit.piece("pump_jack")
    for sx in (-1, 1):
        p.box((0.22, 3.4, 0.24), loc=(sx * 0.75, 0, 0.12), material="SteelDark", bevel=0.008)
    for sx in (-1, 1):
        p.bar((sx * 0.7, -1.2, 0.2), (sx * 0.35, 0.1, 2.35), 0.15, material="Steel", square=True)
        p.bar((sx * 0.7, 1.1, 0.2), (sx * 0.35, 0.1, 2.35), 0.15, material="Steel", square=True)
    p.box((0.9, 0.9, 0.4), loc=(0, 0.1, 2.4), material="Rust", bevel=0.01)
    p.box((0.55, 3.6, 0.32), loc=(0, 0.2, 2.75), material="Rust", bevel=0.012)
    p.cyl(0.62, 0.5, loc=(0, -1.35, 2.75), rot=(0, math.pi / 2, 0), segments=18, material="SteelDark")
    p.box((0.65, 0.9, 0.9), loc=(0, -1.75, 2.25), material="Rust", bevel=0.01)
    p.bar((0.28, -1.35, 2.75), (0.28, -1.9, 0.9), 0.10, material="Steel", square=True)
    p.cyl(0.9, 0.12, loc=(0.55, 1.1, 1.35), rot=(0, math.pi / 2, 0), segments=20,
          material="SteelDark")
    p.cyl(0.55, 0.10, loc=(-0.55, 1.1, 1.35), rot=(0, math.pi / 2, 0), segments=18,
          material="Orange")
    p.bar((0.55, 1.1, 1.35), (0.55, -1.35, 2.75), 0.09, material="Steel", square=True)
    p.box((0.5, 1.2, 0.5), loc=(-1.1, 1.1, 0.45), material="SteelDark", bevel=0.01)
    p.box((0.42, 0.9, 0.42), loc=(-1.1, 1.1, 0.95), material="Graphite", bevel=0.01)
    p.quad(1.0, 0.34, loc=(0.12, -1.42, 0.55), rot=(0, 0, math.pi / 2),
           material=kit.decal("decal_pump_02.png", 1.2))
    return p


def storage_tank():
    p = kit.piece("storage_tank")
    height = 7.0
    radius = 3.0
    p.cyl(radius, height, loc=(0, 0, height / 2), segments=28, material="Hull")
    p.cyl(radius + 0.04, 0.5, loc=(0, 0, height - 0.25), segments=28, material="Rust")
    for z in (1.6, 3.2, 4.8):
        p.cyl(radius + 0.05, 0.12, loc=(0, 0, z), segments=28, material="RustDark")
    p.cyl(radius * 0.96, 0.10, loc=(0, 0, height + 0.05), segments=28, material="Rust")
    p.cyl(1.2, 0.7, loc=(0, 0, height + 0.4), segments=16, material="SteelDark")
    p.rail(radius * 1.5, loc=(0, radius + 0.12, height + 0.05), rot=(0, 0, 0), height=1.05,
           material="Steel", post_material="SteelDark", spacing=2.2)
    p.ladder(height + 0.2, loc=(radius + 0.14, 1.2, 0), width=0.5, cage=True,
             material="Steel", rung_material="SteelDark")
    # Seal band, wrapped as four quads so it follows the tank like a real painted band.
    for i in range(4):
        a = i * math.pi / 2
        p.quad(radius * 1.5, 0.34,
               loc=(math.sin(a) * (radius + 0.01), math.cos(a) * (radius + 0.01), 5.6),
               rot=(0, 0, a), material=kit.decal("decal_seal_band_rust.png", 1.0))
    p.pipe((radius * 0.2, -radius, 0.4), (radius * 0.2, -radius - 2.0, 0.4), 0.22,
           material="Steel", flange_material="SteelDark", segments=14)
    return p


def derrick_section():
    """One 4 m lattice section of the derrick tower; three stack into the 12 m crown."""
    p = kit.piece("derrick_section_4m")
    half_b, half_t = 1.5, 1.05
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.bar((sx * half_b, sy * half_b, 0), (sx * half_t, sy * half_t, 4.0), 0.22,
                  material="Rust", square=True)
    for b in range(3):
        z0, z1 = 4.0 * b / 3, 4.0 * (b + 1) / 3
        h0 = half_b + (half_t - half_b) * (b / 3)
        h1 = half_b + (half_t - half_b) * ((b + 1) / 3)
        for face in range(4):
            a0 = math.pi * 0.5 * face
            a1 = a0 + math.pi * 0.5
            p.bar((math.cos(a0) * h0, math.sin(a0) * h0, z0),
                  (math.cos(a1) * h1, math.sin(a1) * h1, z1), 0.10, material="RustDark",
                  square=True)
            p.bar((math.cos(a1) * h0, math.sin(a1) * h0, z0),
                  (math.cos(a0) * h1, math.sin(a0) * h1, z1), 0.10, material="RustDark",
                  square=True)
            p.bar((math.cos(a0) * h1, math.sin(a0) * h1, z1),
                  (math.cos(a1) * h1, math.sin(a1) * h1, z1), 0.12, material="SteelDark",
                  square=True)
    p.box((half_b * 2 + 0.2, half_b * 2 + 0.2, 0.10), loc=(0, 0, 0.05), material="SteelDark",
          bevel=0.006)
    p.quad(2.4, 0.24, loc=(0, -half_b * 0.92, 0.55), material=kit.decal("decal_hazard_band.png", 1.0))
    p.box((0.9, 0.9, 0.8), loc=(0.0, 0.0, 3.0), material="SteelDark", bevel=0.008)
    p.cyl(0.12, 1.2, loc=(0, 0, 3.8), segments=10, material="Steel")
    return p


def derrick_crown():
    p = kit.piece("derrick_crown_4m")
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.bar((sx * 1.05, sy * 1.05, 0), (sx * 0.55, sy * 0.55, 3.0), 0.20, material="Rust",
                  square=True)
    p.box((1.4, 1.4, 0.18), loc=(0, 0, 3.05), material="SteelDark", bevel=0.008)
    for sx in (-1, 1):
        p.box((0.16, 1.6, 0.16), loc=(sx * 0.6, 0, 3.5), material="Steel", bevel=0.006)
    p.box((1.4, 0.16, 0.16), loc=(0, 0, 3.6), material="Steel", bevel=0.006)
    p.cyl(0.55, 0.9, loc=(0, 0, 2.5), rot=(math.pi / 2, 0, 0), segments=16, material="SteelDark")
    p.quad(1.3, 0.5, loc=(0, -1.02, 1.2), material=kit.decal("decal_caution_deck.png", 1.2))
    return p


def control_console():
    p = kit.piece("control_console")
    p.box((2.2, 0.8, 0.06), loc=(0, 0, 1.02), material="Graphite", bevel=0.008)
    for sx in (-1, 1):
        p.box((0.10, 0.7, 1.0), loc=(sx * 1.05, 0, 0.5), material="SteelDark", bevel=0.006)
    p.box((2.0, 0.72, 0.10), loc=(0, 0, 0.86), material="CabinDark", bevel=0.006)
    for i in range(3):
        p.box((0.55, 0.06, 0.38), loc=(-0.7 + i * 0.7, -0.36, 1.32), rot=(0.28, 0, 0),
              material="Graphite", bevel=0.004)
        p.box((0.48, 0.02, 0.30), loc=(-0.7 + i * 0.7, -0.40, 1.32), rot=(0.28, 0, 0),
              material="StripCyan" if i != 1 else "StripRed", bevel=0.0)
    for i in range(8):
        p.box((0.09, 0.09, 0.03), loc=(-0.85 + i * 0.24, 0.18, 1.07), material="Hazard",
              bevel=0.002)
    p.quad(0.7, 0.24, loc=(-0.62, -0.42, 1.08), rot=(0.28, 0, 0),
           material=kit.decal("decal_pump_02.png", 1.0))
    return p


def bunk_unit():
    p = kit.piece("bunk_unit")
    for sx in (-1, 1):
        p.box((0.08, 0.9, 1.85), loc=(sx * 1.0, 0, 0.925), material="SteelDark", bevel=0.006)
    for z in (0.42, 1.32):
        p.box((2.05, 0.92, 0.10), loc=(0, 0, z), material="Rust", bevel=0.008)
        p.box((1.95, 0.84, 0.14), loc=(0, 0, z + 0.09), material="Cabin", bevel=0.01)
        p.box((1.95, 0.2, 0.08), loc=(0, -0.3, z + 0.18), material="CabinDark", bevel=0.006)
        p.rail(2.0, loc=(0, 0.42, z + 0.12), height=0.32, material="Steel",
               post_material="Steel", spacing=1.0, toe=False)
    p.box((0.55, 0.5, 0.6), loc=(1.35, 0, 0.3), material="SteelDark", bevel=0.008)
    return p


def valve_manifold():
    p = kit.piece("valve_manifold")
    p.box((2.2, 0.9, 1.0), loc=(0, 0, 0.5), material="RustDark", bevel=0.01)
    p.pipe((-1.1, -0.1, 0.85), (1.1, -0.1, 0.85), 0.16, material="Steel",
           flange_material="SteelDark", flanges=3, segments=14)
    for i in range(3):
        x = -0.7 + i * 0.7
        p.cyl(0.30, 0.06, loc=(x, -0.28, 0.85), rot=(math.pi / 2, 0, 0), segments=16,
              material="Orange" if i else "Hazard")
        p.bar((x, -0.1, 0.85), (x, 0.55, 0.85), 0.05, material="Steel")
        p.cyl(0.09, 0.14, loc=(x, 0.6, 0.85), rot=(math.pi / 2, 0, 0), segments=10,
              material="SteelDark")
    p.quad(0.9, 0.32, loc=(0, -0.46, 0.55), material=kit.decal("decal_hazard_band_rust.png", 1.0))
    return p


def skid():
    p = kit.piece("skid_pump")
    p.box((2.4, 1.2, 0.14), loc=(0, 0, 0.07), material="SteelDark", bevel=0.008)
    p.cyl(0.55, 1.5, loc=(0, 0, 0.62), rot=(0, math.pi / 2, 0), segments=18, material="Rust")
    p.box((0.6, 0.7, 0.5), loc=(-1.0, 0, 0.5), material="Steel", bevel=0.01)
    p.pipe((-1.4, 0, 0.5), (1.3, 0, 0.5), 0.14, material="Steel", flange_material="SteelDark",
           flanges=2, segments=12)
    p.box((0.3, 0.3, 0.3), loc=(1.35, 0, 0.9), material="Gray", bevel=0.006) if False else None
    p.box((0.3, 0.3, 0.3), loc=(1.35, 0, 0.9), material="SteelDark", bevel=0.006)
    return p


def crate():
    p = kit.piece("crate_1_2")
    p.box((1.2, 1.2, 1.2), loc=(0, 0, 0.6), material="Hull", bevel=0.01)
    for sx in (-1, 1):
        p.box((0.10, 1.22, 0.10), loc=(sx * 0.5, 0, 0.14), material="SteelDark", bevel=0.004)
        p.box((0.10, 1.22, 0.10), loc=(sx * 0.5, 0, 1.06), material="SteelDark", bevel=0.004)
    p.quad(0.85, 0.4, loc=(0, -0.61, 0.7), material=kit.decal("decal_pixel_glyph.png", 1.0))
    p.quad(0.8, 0.16, loc=(0, -0.61, 0.28), material=kit.decal("decal_hazard_band_rust.png", 1.0))
    return p


def barrel():
    p = kit.piece("barrel_0_6")
    p.cyl(0.30, 0.88, loc=(0, 0, 0.44), segments=14, material="Rust")
    for z in (0.24, 0.64):
        p.cyl(0.315, 0.06, loc=(0, 0, z), segments=14, material="SteelDark")
    p.cyl(0.28, 0.02, loc=(0, 0, 0.89), segments=14, material="Steel")
    return p


# --- lighting ------------------------------------------------------------------------------------

def light_flood():
    p = kit.piece("light_flood")
    p.box((0.12, 0.12, 0.30), loc=(0, 0, 0.15), material="SteelDark", bevel=0.004)
    p.box((0.5, 0.36, 0.12), loc=(0, -0.18, 0.30), material="SteelDark", bevel=0.008)
    p.box((0.42, 0.03, 0.02), loc=(0, -0.36, 0.33), material="StripCool", bevel=0.0)
    p.box((0.44, 0.30, 0.02), loc=(0, -0.18, 0.22), material="StripCool", bevel=0.0)
    return p


def light_ceiling():
    p = kit.piece("light_ceiling_tube")
    p.box((1.5, 0.22, 0.09), loc=(0, 0, 0.045), material="Hull", bevel=0.006)
    p.box((1.36, 0.13, 0.03), loc=(0, 0, 0.005), material="StripCool", bevel=0.0)
    return p


def light_emergency():
    p = kit.piece("light_emergency")
    p.box((0.32, 0.16, 0.16), loc=(0, 0, 0.08), material="Graphite", bevel=0.006)
    p.box((0.26, 0.03, 0.10), loc=(0, -0.09, 0.08), material="StripRed", bevel=0.0)
    return p


def beacon_mast():
    p = kit.piece("beacon_mast_6m")
    p.cyl(0.08, 6.0, loc=(0, 0, 3.0), segments=8, material="SteelDark")
    for i in range(3):
        z = 1.4 + i * 1.6
        p.box((1.1, 0.05, 0.05), loc=(0, 0, z), material="SteelDark", bevel=0.002)
        for sx in (-1, 1):
            p.bar((sx * 0.55, 0, z), (0, 0, z + 0.75), 0.03, material="SteelDark", square=True)
    p.box((0.34, 0.34, 0.34), loc=(0, 0, 6.1), material="Graphite", bevel=0.01)
    p.box((0.28, 0.28, 0.06), loc=(0, 0, 6.3), material="StripRed", bevel=0.0)
    return p


# --- build ---------------------------------------------------------------------------------------

def build():
    deck_module("deck_4x4")
    deck_module("deck_4x4_grate", grate=True)
    deck_module("deck_4x4_hazard", hazard=True)
    deck_module("deck_4x4_hatch", hatch=True)
    lattice_column("lattice_column_3m6", LEVEL)
    lattice_frame()
    cabin_wall("wall_cabin_4x4")
    cabin_wall("wall_cabin_4x4_window", window=True)
    cabin_wall("wall_cabin_4x4_bulkhead", material="Hull")
    cabin_wall("wall_cabin_door_4x4", door=True)
    door_leaf("door_leaf_cabin")
    cabin_roof()
    cabin_ceiling()
    cabin_floor()
    pipe_run()
    pipe_riser()
    ladder_caged()
    catwalk()
    gangway()
    rail()
    stairs_deck()
    pump_jack()
    storage_tank()
    derrick_section()
    derrick_crown()
    control_console()
    bunk_unit()
    valve_manifold()
    skid()
    crate()
    barrel()
    light_flood()
    light_ceiling()
    light_emergency()
    beacon_mast()


if __name__ == "__main__":
    build()
    K.run(kit, os.path.join(K.ROOT, "game", "assets", "environment", "structures", "oil_platform",
                            "oil_platform_kit.glb"),
          os.path.join(K.HERE, "oil_platform_kit.blend"))
