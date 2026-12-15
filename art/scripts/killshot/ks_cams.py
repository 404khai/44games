# Turntable / close-up cameras for the game-scale (≈2 m) character.
ENV = C["Environment"]
for n in ("Ground",): pass
O["Platform"].location.z = -0.01
CAMS = {
    "front": cam("KS_Cam_Front", (0, -7.2, 1.15), (0, 0, 1.0), 70, ENV),
    "back": cam("KS_Cam_Back", (0, 7.2, 1.15), (0, 0, 1.0), 70, ENV),
    "side": cam("KS_Cam_Side", (7.2, 0, 1.15), (0, 0, 1.0), 70, ENV),
    "side_r": cam("KS_Cam_SideR", (-7.2, 0, 1.15), (0, 0, 1.0), 70, ENV),
    "q": cam("KS_Cam_3Q", (-4.3, -5.6, 1.6), (0, 0, 1.0), 70, ENV),
    "q_l": cam("KS_Cam_3QL", (4.3, -5.6, 1.6), (0, 0, 1.0), 70, ENV),
}
def shoot(views, prefix, rx=1080, ry=1350, pct=50, tpose=False):
    out = []
    for v in views:
        c = CAMS[v]
        if tpose:
            c.data.lens = 50
        else:
            c.data.lens = 70
        out.append(snap(prefix + v + ".png", c, rx, ry, pct))
    return out
