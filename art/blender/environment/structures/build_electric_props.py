"""Build the DROP electric-prop kit: the hardware that sparks inside the facilities.

Khai's brief: "put electricity sparks, inside the facility". The visual effect lives in
`game/scenes/vfx/spark_*.tscn`; this file models the things the sparks come out of -- an exposed
conduit junction box, a torn cable run, a broken transformer, a damaged ceiling panel, a conduit
pipe and a distribution board -- so the emitter sits on real hardware rather than floating.

All pieces are built to read at gameplay distance in fog: a hard silhouette, one signal colour
where the power would show, and a hazard mark or code for the close look.

    blender -b --factory-startup -P art/blender/environment/structures/build_electric_props.py
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import kitlib as K

PALETTE = {
    "Hull": ("#D9DCD6", 0.50, 0.05),
    "HullDark": ("#9BA3A8", 0.55, 0.10),
    "Graphite": ("#1C1E21", 0.35, 0.35),
    "Steel": ("#8E9499", 0.40, 1.00),
    "SteelDark": ("#34383D", 0.45, 0.90),
    "Copper": ("#AA6840", 0.35, 0.90),
    "Rubber": ("#141517", 0.85, 0.00),
    "Hazard": ("#FFD21F", 0.45, 0.05),
    "Orange": ("#FF6A1A", 0.45, 0.05),
    "Acid": ("#C8FF1E", 0.45, 0.00),
    "Void": ("#0A0B0D", 0.30, 0.00),
    "StripCool": ("#E8F4F8", 0.40, 0.00),
    "StripCyan": ("#22E0D6", 0.40, 0.00),
    "StripAcid": ("#C8FF1E", 0.40, 0.00),
    "StripRed": ("#FF2A3D", 0.40, 0.00),
}
EMISSIVE = {"StripCool": 4.0, "StripCyan": 4.0, "StripAcid": 4.0, "StripRed": 4.0}

kit = K.Kit("electric", PALETTE, EMISSIVE)


def junction_box():
    """An exposed conduit junction box, cover hanging open, terminals showing."""
    p = kit.piece("conduit_junction_box")
    p.box((0.62, 0.26, 0.9), loc=(0, 0, 0.45), material="Hull", bevel=0.012)
    p.box((0.66, 0.28, 0.06), loc=(0, 0, 0.03), material="HullDark", bevel=0.004)
    p.box((0.68, 0.30, 0.06), loc=(0, 0, 0.87), material="HullDark", bevel=0.004)
    # Open interior: dark cavity, terminal block, three copper tails.
    p.box((0.46, 0.12, 0.5), loc=(0, -0.06, 0.5), material="Void", bevel=0.004)
    p.box((0.34, 0.10, 0.16), loc=(0, -0.04, 0.32), material="Graphite", bevel=0.004)
    for i in range(3):
        p.bar((-0.12 + i * 0.12, -0.08, 0.36), (-0.20 + i * 0.14, -0.20, 0.52), 0.022,
              material="Copper")
        p.cyl(0.03, 0.05, loc=(-0.12 + i * 0.12, -0.07, 0.42), segments=8, material="Copper")
    # The cover, swung open on its hinge.
    p.box((0.62, 0.03, 0.86), loc=(0.32, -0.34, 0.45), rot=(0, 0.5, 0), material="Hull",
          bevel=0.008)
    p.quad(0.5, 0.3, loc=(0, -0.135, 0.7), material=kit.decal("decal_hazard_band.png", 1.0))
    p.quad(0.42, 0.24, loc=(0, -0.135, 0.6), rot=(0, 0, 0),
           material=kit.decal("decal_pixel_glyph.png", 1.0))
    for sy in (-1, 1):
        p.cyl(0.06, 0.4, loc=(0, 0, -0.18 + 0.0), rot=(math.pi / 2, 0, 0), segments=10,
              material="SteelDark")
    return p


def cable_run():
    """A torn cable run in tray, with the broken ends hanging and sparking."""
    p = kit.piece("cable_run_torn")
    p.box((2.0, 0.24, 0.05), loc=(0, 0, 0.025), material="SteelDark", bevel=0.006)
    for sx in (-1, 1):
        p.box((0.05, 0.24, 0.12), loc=(sx * 0.97, 0, 0.11), material="SteelDark", bevel=0.004)
    # Intact half, then the tray tears and the cables fall.
    for i in range(3):
        p.pipe((-0.98, -0.06 + i * 0.06, 0.09), (0.25, -0.06 + i * 0.06, 0.09), 0.028,
               material="Rubber", flange_material="Steel", flanges=1, segments=8)
    p.box((0.3, 0.26, 0.30), loc=(0.45, 0, 0.02), rot=(0, 0.4, 0), material="SteelDark",
          bevel=0.006)
    ends = [(0.55, 0.05), (0.62, 0.36), (0.5, 0.7)]
    for i, (x, z) in enumerate(ends):
        p.bar((x, -0.06 + i * 0.06, 0.09), (x + 0.18, -0.10 + i * 0.10, -z), 0.026,
              material="Rubber")
        p.bar((x + 0.18, -0.10 + i * 0.10, -z), (x + 0.30, -0.16 + i * 0.12, -z - 0.12), 0.02,
              material="Copper")
    p.quad(0.7, 0.28, loc=(-0.5, -0.126, 0.16), material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def transformer():
    """A dead transformer: finned body, burned and opened, one terminal arcing."""
    p = kit.piece("transformer_broken")
    p.box((1.6, 1.0, 0.2), loc=(0, 0, 0.1), material="SteelDark", bevel=0.01)
    p.box((1.3, 0.9, 1.1), loc=(0, 0, 0.75), material="HullDark", bevel=0.014)
    for i in range(9):
        p.box((0.06, 0.86, 0.9), loc=(-0.6 + i * 0.15, 0, 0.75), material="Hull", bevel=0.004)
    # Blown front: a scorched hole with copper spill and a ruptured bushings stack.
    p.box((0.5, 0.12, 0.5), loc=(0.2, -0.48, 0.8), rot=(0.1, 0, 0.15), material="Void",
          bevel=0.006)
    for i in range(4):
        p.bar((-0.1 + i * 0.16, -0.5, 1.0), (0.1 + i * 0.2, -0.62, 0.72), 0.02,
              material="Copper")
    for i in range(3):
        p.cyl(0.11, 0.34, loc=(-0.42 + i * 0.42, 0, 1.45), segments=10, material="Rubber")
        p.cyl(0.13, 0.06, loc=(-0.42 + i * 0.42, 0, 1.62), segments=10, material="Copper")
    p.box((1.36, 0.94, 0.1), loc=(0, 0, 1.32), material="Hull", bevel=0.006)
    p.box((0.4, 0.4, 0.06), loc=(0.5, 0, 1.36), material="Graphite", bevel=0.004)
    p.box((0.34, 0.06, 0.34), loc=(0.5, 0, 1.40), rot=(0, 0, 0.6), material="StripRed", bevel=0.0)
    p.quad(0.9, 0.4, loc=(0, -0.456, 0.9), rot=(0, 0, 0),
           material=kit.decal("decal_hazard_band.png", 1.0))
    p.quad(0.7, 0.35, loc=(-0.3, -0.456, 0.5), material=kit.decal("decal_pixel_glyph.png", 1.0))
    return p


def ceiling_panel():
    """A damaged ceiling panel hanging by one corner, its conduit torn out above."""
    p = kit.piece("ceiling_panel_damaged")
    p.box((1.8, 1.8, 0.1), loc=(0, 0, 0.15), rot=(0.16, 0, 0.05), material="Hull", bevel=0.006)
    p.box((1.7, 1.7, 0.04), loc=(0, 0, 0.21), rot=(0.16, 0, 0.05), material="HullDark",
          bevel=0.002)
    for i in range(3):
        p.box((1.6, 0.08, 0.05), loc=(0, -0.6 + i * 0.6, 0.24), rot=(0.16, 0, 0.05),
              material="SteelDark", bevel=0.002)
    # The hole: dark void above the panel, severed hangers and a curled conduit.
    p.box((0.9, 0.9, 0.06), loc=(0.55, 0.55, 0.02), material="Void", bevel=0.004)
    for i in range(2):
        p.bar((-0.6 + i * 1.2, -0.6, 0.55), (-0.6 + i * 1.2, -0.6, 0.9), 0.02,
              material="SteelDark")
    p.bar((0.4, 0.5, 0.1), (0.62, 0.62, 0.72), 0.03, material="SteelDark")
    p.bar((0.62, 0.62, 0.72), (0.5, 0.54, 0.95), 0.02, material="Copper")
    p.quad(0.8, 0.3, loc=(-0.2, 0, 0.5), rot=(0, 0, 0),
           material=kit.decal("decal_hazard_band.png", 1.0))
    return p


def conduit_pipe():
    p = kit.piece("conduit_pipe_2m")
    p.pipe((-1.0, 0, 0.15), (1.0, 0, 0.15), 0.12, material="SteelDark",
           flange_material="Steel", flanges=2, segments=12)
    for sx in (-1, 1):
        p.box((0.12, 0.3, 0.06), loc=(sx * 0.72, 0, 0.0), material="Steel", bevel=0.004)
    p.box((0.2, 0.34, 0.1), loc=(0.3, 0, 0.02), material="Steel", bevel=0.006)
    p.quad(0.5, 0.22, loc=(0.3, -0.151, 0.16), material=kit.decal("decal_pixel_glyph.png", 1.0))
    return p


def distribution_board():
    p = kit.piece("distribution_board")
    p.box((1.0, 0.3, 1.4), loc=(0, 0, 0.7), material="Hull", bevel=0.012)
    p.box((1.04, 0.34, 0.08), loc=(0, 0, 1.44), material="SteelDark", bevel=0.004)
    p.box((0.8, 0.06, 1.0), loc=(0.05, -0.16, 0.75), rot=(0, 0, 0.06), material="HullDark",
          bevel=0.004)
    for i in range(4):
        p.box((0.14, 0.08, 0.1), loc=(-0.28 + i * 0.18, -0.19, 1.06), material="Graphite",
              bevel=0.002)
        p.box((0.1, 0.03, 0.04), loc=(-0.28 + i * 0.18, -0.23, 1.06),
              material="StripAcid" if i % 2 else "StripRed", bevel=0.0)
    for i in range(3):
        p.box((0.6, 0.05, 0.08), loc=(0, -0.19, 0.8 - i * 0.16), material="Steel", bevel=0.002)
    p.quad(0.6, 0.4, loc=(-0.2, -0.16, 0.36), material=kit.decal("decal_hazard_band.png", 1.0))
    p.cyl(0.07, 0.4, loc=(0, 0, -0.1), segments=10, material="SteelDark")
    return p


def build():
    junction_box()
    cable_run()
    transformer()
    ceiling_panel()
    conduit_pipe()
    distribution_board()


if __name__ == "__main__":
    build()
    K.run(kit, os.path.join(K.ROOT, "game", "assets", "environment", "structures", "electric",
                            "electric_props.glb"),
          os.path.join(K.HERE, "electric_props.blend"))
