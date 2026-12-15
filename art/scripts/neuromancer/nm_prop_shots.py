"""Studio shots for one device (deck / tablet / dagger) on its own blend file."""
import bpy, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import nm_render as NR

SHOTS = {
    "deck": [("deck_34", (0.60, -0.72, 0.50), (0.0, 0.02, 0.10), 70, (1200, 900)),
             ("deck_top", (0.18, -0.50, 0.86), (0.0, 0.02, 0.06), 70, (1200, 900)),
             ("deck_front", (0.02, -0.90, 0.28), (0.0, 0.0, 0.11), 70, (1200, 900)),
             ("deck_screen", (-0.10, -0.46, 0.42), (0.02, 0.10, 0.20), 95, (1200, 900)),
             ("deck_closed", (0.44, -0.52, 0.34), (0.0, 0.0, 0.04), 70, (1200, 900))],
    "tablet": [("tablet_34", (0.54, -0.66, 0.44), (0.0, 0.02, 0.06), 70, (1200, 900)),
               ("tablet_top", (0.16, -0.44, 0.72), (0.0, 0.02, 0.04), 70, (1200, 900)),
               ("tablet_front", (0.02, -0.82, 0.22), (0.0, 0.0, 0.06), 70, (1200, 900))],
    "dagger": [("dagger_34", (0.34, -0.40, 0.24), (0.0, -0.12, 0.01), 85, (1200, 900)),
               ("dagger_side", (0.52, -0.06, 0.06), (0.0, -0.12, 0.0), 85, (1200, 900)),
               ("dagger_grip", (0.16, -0.16, 0.13), (0.0, -0.05, 0.02), 100, (1200, 900))],
}


def set_deck_state(state):
    """Drive the deck's modelled states through their real pivots."""
    import math
    hinge = bpy.data.objects.get("Hinge_Lid")
    fq = bpy.data.objects.get("Hinge_FoldQR")
    fs = bpy.data.objects.get("Hinge_FoldSys")
    if not hinge:
        return
    ang = {"closed": 0.0, "open": math.radians(-108), "deploy": math.radians(-114)}[state]
    fold = {"closed": 0.0, "open": math.radians(-104), "deploy": math.radians(-114)}[state]
    hinge.rotation_euler = (ang, 0, 0)
    for f in (fq, fs):
        if f:
            f.rotation_euler = (0, fold, 0)
    bpy.context.view_layer.update()


def main():
    a = NR.argv()
    asset = a.get("asset", "deck")
    out = a.get("out", os.path.expanduser("~/.capy/work/CAPY-18"))
    samples = int(a.get("samples", 30))
    NR.cycles(samples)
    cam = NR.studio(key=800, fill=250, rim=430, back=190)
    bpy.data.objects["NM_Floor"].location = (0, 0, -0.085)
    if asset == "deck" and a.get("state"):
        set_deck_state(a["state"])
    if asset == "deck" and not a.get("state"):
        set_deck_state("open")
    for name, pos, tgt, lens, res in SHOTS[asset]:
        NR.aim(cam, pos, tgt, lens=lens)
        NR.shot(os.path.join(out, name), res, samples)
    print("PROP SHOTS DONE", asset)


if __name__ == "__main__":
    main()
