"""The Neuromancer's print atlas, drawn from references/neuromancer.jpeg.

Every graphic on the sheet, laid out as named panels in one 2048x2048 sheet:

    face        the red glyph face plate (emissive)
    crownK/sys  helmet crown stencils
    k15/uest    helmet side pods
    tplate      pale 'T' glyph plate (chest, deltoid, thigh)
    emblem      the big UESC psi mark across the chest
    cross       register crosshair
    micro_a/b   printed text blocks
    esc / uesc  chest band and abdomen wordmarks
    rs_l / rs_r the R-| |-S waist band halves
    arrows      the triple chevrons on the thigh tops
    dplate      the 'D' crotch plate
    lime_l/r    the pack wings: U-S / E-C with the crosshair
    c1 / c4     pack tags with chg. / DIV.
    packchev    the chevron + hazard centre panel
    hazard      diagonal stripes
    n257/pside  the pack's outboard panels
    n3/n4/n6    knee and thigh numbers
    aio         AIO//4b3 vertical microtext
    qr_big      the upper-back UESC/QR plate
    bootx       boot crosses
    h1 / farc   forearm lettering
    lamp        the right forearm lamp
    screen      the dock screen (emissive)
    port        tendril port label
    scross      the pale cross on the shoulder plate

Quad panels are drawn at the aspect of the quad they land on, so lettering is
never stretched: see Atlas.frame().
"""
import json
import math
import os
import random
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "art", "textures", "neuromancer")
FONTS = os.path.join(REPO, "game", "assets", "ui", "fonts")
os.makedirs(OUT, exist_ok=True)

INK = (10, 11, 13)
INK2 = (10, 15, 12)
WHITE = (198, 208, 194)
SAGE = (146, 158, 144)
SAGE_D = (112, 126, 110)
GREEN = (42, 58, 47)
GREEN_D = (22, 32, 25)
GREEN_L = (54, 78, 60)
KHAKI = (107, 122, 92)
LIME = (206, 214, 62)
LIME_D = (168, 178, 46)
GREY = (178, 184, 186)
GREY_D = (140, 148, 150)
RED = (255, 48, 40)
HAZ = (232, 201, 60)


def F(size, weight="bold", mono=False):
    if mono:
        name = "SpaceMono-Bold.ttf" if weight == "bold" else "SpaceMono-Regular.ttf"
    else:
        name = {"bold": "SairaExtraCondensed-Bold.ttf",
                "semi": "SairaExtraCondensed-SemiBold.ttf"}.get(weight, "SairaExtraCondensed-Bold.ttf")
    return ImageFont.truetype(os.path.join(FONTS, name), max(6, int(size)))


def tw(d, text, font):
    b = d.textbbox((0, 0), text, font=font)
    return b[2] - b[0], b[3] - b[1], b


def center(d, xy, text, font, fill):
    w, h, b = tw(d, text, font)
    d.text((xy[0] - w / 2 - b[0], xy[1] - h / 2 - b[1]), text, font=font, fill=fill)


def left(d, xy, text, font, fill, tracking=0):
    if tracking <= 0:
        d.text(xy, text, font=font, fill=fill)
        return
    x = xy[0]
    for ch in text:
        d.text((x, xy[1]), ch, font=font, fill=fill)
        x += d.textlength(ch, font=font) + tracking


def qr(d, x0, y0, size, fg, bg, modules=21, seed=0):
    rnd = random.Random(seed)
    m = size / modules
    d.rectangle([x0, y0, x0 + size, y0 + size], fill=bg)
    grid = [[rnd.random() > 0.48 for _ in range(modules)] for _ in range(modules)]

    def finder(cx, cy):
        for i in range(7):
            for j in range(7):
                on = i in (0, 6) or j in (0, 6) or (2 <= i <= 4 and 2 <= j <= 4)
                grid[cy + j][cx + i] = on
    finder(0, 0)
    finder(modules - 7, 0)
    finder(0, modules - 7)
    for y in range(modules):
        for x in range(modules):
            if grid[y][x]:
                d.rectangle([x0 + x * m, y0 + y * m,
                             x0 + (x + 1) * m - 0.6, y0 + (y + 1) * m - 0.6], fill=fg)


def barcode(d, x0, y0, w, h, fg, seed=3):
    rnd = random.Random(seed)
    x = x0
    while x < x0 + w:
        bw = rnd.choice([1, 1, 2, 3]) * (w / 90.0)
        if rnd.random() > 0.42:
            d.rectangle([x, y0, x + bw, y0 + h], fill=fg)
        x += bw * 1.7


def hazard(d, box, c1, c2, step=None):
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    step = step or h * 0.5
    d.rectangle(box, fill=c2)
    n = int((w + h) / step) + 2
    for i in range(n):
        ox = x0 - h + i * step * 2
        d.polygon([(ox, y0), (ox + step, y0), (ox - h + step, y1), (ox - h, y1)], fill=c1)


# =========================================================== character atlas =
class Atlas:
    def __init__(self, w, h, bg=INK):
        self.w, self.h = w, h
        self.img = Image.new("RGB", (w, h), bg)
        self.d = ImageDraw.Draw(self.img)
        self.glow = Image.new("RGB", (w, h), (0, 0, 0))
        self.g = ImageDraw.Draw(self.glow)
        self.rects = {}

    def add(self, name, box):
        x0, y0, x1, y1 = box
        self.rects[name] = [round(x0 / self.w, 6), round(1 - y1 / self.h, 6),
                            round(x1 / self.w, 6), round(1 - y0 / self.h, 6)]
        return box

    def frame(self, name, box, aspect, fn, glow=None):
        """Draw a panel at its true aspect, then store it stretched into `box`.

        `aspect` is width/height of the quad the panel lands on, so text drawn here
        arrives on the model undistorted. fn(draw, w, h) paints the panel."""
        x0, y0, x1, y1 = self.add(name, box)
        bw, bh = int(x1 - x0), int(y1 - y0)
        iw = bw
        ih = max(8, int(round(bw / max(aspect, 0.05))))
        art = Image.new("RGB", (iw, ih), GREEN)
        fn(art, ImageDraw.Draw(art), iw, ih)
        self.img.paste(art.resize((bw, bh), Image.LANCZOS), (x0, y0))
        if glow is not None:
            gart = Image.new("RGB", (iw, ih), (0, 0, 0))
            glow(gart, ImageDraw.Draw(gart), iw, ih)
            self.glow.paste(gart.resize((bw, bh), Image.LANCZOS), (x0, y0))
        return box

    def save(self, stem, glow_strength=1.0):
        self.img.save(os.path.join(OUT, stem + ".png"))
        g = self.glow.point(lambda v: min(255, int(v * glow_strength)))
        g.save(os.path.join(OUT, stem + "_glow.png"))
        json.dump(self.rects, open(os.path.join(OUT, stem + "_rects.json"), "w"), indent=1,
                  sort_keys=True)
        print("atlas %-18s %dx%d  %d panels" % (stem, self.w, self.h, len(self.rects)))


# ------------------------------------------------------------------ glyphs ---
def psi_glyph(d, cx, cy, s, fill):
    """The UESC chest mark: stem, low crossbar, and the top arm that hooks down.

    Proportions traced off references/neuromancer.jpeg (chest emblem)."""
    def box(x0, y0, x1, y1):
        d.rectangle([cx - s / 2 + x0 * s, cy - s / 2 + y0 * s,
                     cx - s / 2 + x1 * s, cy - s / 2 + y1 * s], fill=fill)
    box(0.13, 0.20, 0.24, 0.30)     # offset dot
    box(0.28, 0.00, 0.34, 0.09)     # top dash L
    box(0.49, 0.00, 0.55, 0.09)     # top dash R
    box(0.40, 0.12, 0.72, 0.19)     # top arm
    box(0.40, 0.12, 0.48, 0.60)     # stem
    box(0.64, 0.12, 0.72, 0.37)     # hook, down the right
    box(0.18, 0.42, 0.66, 0.50)     # crossbar


def t_glyph(d, cx, cy, s, fill):
    """The little 'T' with flicks (chest corners, deltoid, thigh)."""
    u = s / 100.0
    d.rectangle([cx - 34 * u, cy - 40 * u, cx + 34 * u, cy - 26 * u], fill=fill)
    d.rectangle([cx - 7 * u, cy - 40 * u, cx + 9 * u, cy + 42 * u], fill=fill)
    d.rectangle([cx - 34 * u, cy - 4 * u, cx - 12 * u, cy + 10 * u], fill=fill)
    d.rectangle([cx + 12 * u, cy - 4 * u, cx + 34 * u, cy + 10 * u], fill=fill)


def glyph_six(d, cx, cy, s, fill):
    """The big pale '6/9' rune printed on the right shin."""
    u = s / 100.0
    d.rectangle([cx - 34 * u, cy - 46 * u, cx + 12 * u, cy - 32 * u], fill=fill)
    d.rectangle([cx - 34 * u, cy - 46 * u, cx - 18 * u, cy + 46 * u], fill=fill)
    d.rectangle([cx - 34 * u, cy + 10 * u, cx + 26 * u, cy + 26 * u], fill=fill)
    d.rectangle([cx + 12 * u, cy - 10 * u, cx + 26 * u, cy + 26 * u], fill=fill)
    d.rectangle([cx - 34 * u, cy + 32 * u, cx + 26 * u, cy + 46 * u], fill=fill)


def character_atlas():
    """2048x2048 print atlas for the runner: stencils, wordmarks, hazard, screens."""
    A = Atlas(2048, 2048)
    C = 256
    d, g = A.d, A.g

    def cell(col, row):
        return (col * C, row * C, (col + 1) * C, (row + 1) * C)

    # ---------------------------------------------------- 0,0 red face ------
    def _face(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(9, 10, 10))
        m = 10
        dr.rounded_rectangle([m, m, w - m, h - m], radius=8, outline=RED, width=7)
        dr.rounded_rectangle([m + 7, m + 7, w - m - 7, h - m - 7], radius=5,
                             outline=(120, 22, 20), width=3)
        cx, cy, s = w * 0.5, h * 0.5, min(w, h) * 0.86
        u = s / 100.0
        dr.rectangle([cx - 7 * u, cy - 30 * u, cx + 8 * u, cy + 34 * u], fill=RED)
        dr.rectangle([cx - 27 * u, cy - 30 * u, cx + 28 * u, cy - 17 * u], fill=RED)
        dr.rectangle([cx + 8 * u, cy - 6 * u, cx + 30 * u, cy + 6 * u], fill=RED)
        dr.rectangle([cx - 27 * u, cy + 14 * u, cx - 7 * u, cy + 26 * u], fill=RED)
        dr.rectangle([cx - 7 * u, cy + 34 * u, cx + 8 * u, cy + 43 * u], fill=RED)

    def _face_glow(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(16, 0, 0))
        m = 10
        dr.rounded_rectangle([m, m, w - m, h - m], radius=8, outline=(255, 60, 44), width=7)
        cx, cy, s = w * 0.5, h * 0.5, min(w, h) * 0.86
        u = s / 100.0
        dr.rectangle([cx - 7 * u, cy - 30 * u, cx + 8 * u, cy + 34 * u], fill=(255, 64, 46))
        dr.rectangle([cx - 27 * u, cy - 30 * u, cx + 28 * u, cy - 17 * u], fill=(255, 64, 46))
        dr.rectangle([cx + 8 * u, cy - 6 * u, cx + 30 * u, cy + 6 * u], fill=(255, 64, 46))
        dr.rectangle([cx - 27 * u, cy + 14 * u, cx - 7 * u, cy + 26 * u], fill=(255, 64, 46))
        dr.rectangle([cx - 7 * u, cy + 34 * u, cx + 8 * u, cy + 43 * u], fill=(255, 64, 46))
    A.frame("face", cell(0, 0), 1.0, _face, _face_glow)

    # ------------------------------------------------- 1,0 crown 'K' --------
    def _crown(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=KHAKI)
        dr.rectangle([0, 0, w, int(h * 0.14)], fill=(78, 90, 66))
        dr.rectangle([0, int(h * 0.14), w, int(h * 0.16)], fill=(146, 158, 128))
        left(dr, (w * 0.10, h * 0.24), "K", F(h * 0.46), (18, 22, 16))
        left(dr, (w * 0.44, h * 0.30), "seal 04", F(h * 0.10, mono=True), (58, 70, 50))
        left(dr, (w * 0.44, h * 0.44), "u/esc", F(h * 0.09, mono=True), (58, 70, 50))
        for i in range(3):
            dr.rectangle([w * 0.10, h * (0.66 + i * 0.09), w * 0.10 + w * (0.34 - i * 0.07),
                          h * (0.66 + i * 0.09) + h * 0.035], fill=(58, 70, 50))
    A.frame("crown", cell(1, 0), 1.6, _crown)

    # ------------------------------------------------- 2,0 SYS// rear -------
    def _sys(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_D)
        left(dr, (w * 0.08, h * 0.16), "SYS//", F(h * 0.28), (196, 208, 190))
        left(dr, (w * 0.08, h * 0.54), "cowl.link", F(h * 0.10, mono=True), (120, 140, 118))
        for i in range(3):
            dr.rectangle([w * 0.08, h * (0.72 + i * 0.08), w * 0.08 + w * (0.5 - i * 0.12),
                          h * (0.72 + i * 0.08) + h * 0.03], fill=(96, 112, 92))
    A.frame("sys", cell(2, 0), 1.5, _sys)

    # ------------------------------------------------- 3,0 K15 pod ----------
    def _k15(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        left(dr, (w * 0.09, h * 0.24), "K/5", F(h * 0.34), (176, 188, 172))
        left(dr, (w * 0.09, h * 0.66), "0x2f", F(h * 0.11, mono=True), (150, 172, 148))
        dr.rectangle([w * 0.70, h * 0.20, w * 0.74, h * 0.80], fill=(28, 40, 32))
    A.frame("k15", cell(3, 0), 1.5, _k15)

    # ------------------------------------------------- 4,0 UEST pod ---------
    def _uest(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        left(dr, (w * 0.06, h * 0.20), "UEST", F(h * 0.30), (180, 192, 176))
        left(dr, (w * 0.07, h * 0.60), "+ // 04", F(h * 0.10, mono=True), (146, 170, 146))
        dr.rectangle([w * 0.06, h * 0.80, w * 0.44, h * 0.86], fill=(120, 146, 118))
    A.frame("uest", cell(4, 0), 1.5, _uest)

    # ------------------------------------------------- 5,0 k1s legacy -------
    def _k1s(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=KHAKI)
        left(dr, (w * 0.10, h * 0.18), "K", F(h * 0.40), (18, 22, 16))
        left(dr, (w * 0.42, h * 0.40), "K1S", F(h * 0.22), (48, 58, 40))
        barcode(dr, w * 0.10, h * 0.74, w * 0.72, h * 0.12, (48, 58, 40), seed=6)
    A.frame("k1s", cell(5, 0), 1.5, _k1s)

    # ------------------------------------------------- 6,0 pale T plate -----
    def _tplate(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        dr.rectangle([0, 0, w, h * 0.02], fill=GREEN_D)
        dr.rectangle([0, 0, w, h * 0.04], fill=(120, 134, 118))
        t_glyph(dr, w * 0.5, h * 0.48, min(w, h) * 0.92, (176, 190, 172))
        dr.rectangle([0, h * 0.90, w, h], fill=(124, 138, 120))
    A.frame("tplate", cell(6, 0), 1.0, _tplate)

    # ------------------------------------------------- 7,0 emblem -----------
    def _emblem(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        psi_glyph(dr, w * 0.52, h * 0.52, min(w, h) * 0.98, (170, 184, 166))
    A.frame("emblem", cell(7, 0), 1.0, _emblem)

    # ------------------------------------------------- 0,1 crosshair --------
    def _cross(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        dr.rectangle([w * 0.04, h * 0.48, w * 0.96, h * 0.505], fill=(186, 198, 182))
        dr.rectangle([w * 0.30, h * 0.04, w * 0.315, h * 0.96], fill=(186, 198, 182))
        dr.rectangle([w * 0.04, h * 0.18, w * 0.14, h * 0.195], fill=(120, 138, 118))
        dr.rectangle([w * 0.86, h * 0.18, w * 0.96, h * 0.195], fill=(120, 138, 118))
        left(dr, (w * 0.04, h * 0.72), "r-s", F(h * 0.09, mono=True), (150, 168, 146))
    A.frame("cross", cell(0, 1), 1.0, _cross)

    # ------------------------------------------------- 1,1 micro text -------
    def _micro_a(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        for i, t in enumerate(["//nm3.0041", "seal ok", "chg. 04", "Div. 02",
                               "atd active", "grid relay", "cowl.link", "r-s band"]):
            left(dr, (w * 0.06, h * 0.05 + i * h * 0.115), t, F(h * 0.085, mono=True),
                 (210, 222, 206) if i % 3 == 0 else (138, 160, 136))
    A.frame("micro_a", cell(1, 1), 1.0, _micro_a)

    def _micro_b(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_D)
        for i, t in enumerate(["n-3 // 04", "servo 0x11", "vac 22c", "lock 12",
                               "atd//443", "relay ok", "port L", "weld 07"]):
            left(dr, (w * 0.06, h * 0.05 + i * h * 0.115), t, F(h * 0.085, mono=True),
                 (170, 186, 168) if i % 2 == 0 else (110, 132, 108))
    A.frame("micro_b", cell(2, 1), 1.0, _micro_b)

    # ------------------------------------------------- 3,1 ESC band ---------
    def _esc(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        left(dr, (w * 0.03, h * 0.18), "ESC", F(h * 0.62), (222, 232, 216))
        cx = w * 0.80
        dr.ellipse([cx - h * 0.34, h * 0.16, cx + h * 0.34, h * 0.84],
                   outline=(170, 184, 166), width=max(2, int(h * 0.05)))
        center(dr, (cx, h * 0.50), "S", F(h * 0.42), (170, 184, 166))
    A.frame("esc", cell(3, 1), 3.2, _esc)

    # ------------------------------------------------- 4,1 UESC wordmark ----
    def _uesc(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        left(dr, (w * 0.04, h * 0.16), "UESC", F(h * 0.66), (180, 194, 176),
             tracking=h * 0.02)
        dr.rectangle([w * 0.04, h * 0.88, w * 0.96, h * 0.93], fill=(120, 142, 118))
    A.frame("uesc", cell(4, 1), 2.6, _uesc)

    # ------------------------------------------------- 5,1 R-S halves -------
    def _rs_l(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_L)
        left(dr, (w * 0.04, h * 0.10), "R", F(h * 0.80), (188, 200, 184))
        dr.rectangle([w * 0.46, h * 0.44, w * 0.94, h * 0.56], fill=(188, 200, 184))
    A.frame("rs_l", cell(5, 1), 2.4, _rs_l)

    def _rs_r(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_L)
        left(dr, (w * 0.62, h * 0.10), "S", F(h * 0.80), (188, 200, 184))
        dr.rectangle([w * 0.06, h * 0.44, w * 0.54, h * 0.56], fill=(188, 200, 184))
    A.frame("rs_r", cell(6, 1), 2.4, _rs_r)

    # ------------------------------------------------- 7,1 arrows -----------
    def _arrows(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_D)
        for i in range(3):
            x = w * (0.10 + i * 0.16)
            dr.polygon([(x + w * 0.10, h * 0.24), (x + w * 0.10, h * 0.76),
                        (x, h * 0.50)], fill=(206, 218, 202))
    A.frame("arrows", cell(7, 1), 3.0, _arrows)

    # ------------------------------------------------- 0,2 D plate ----------
    def _dplate(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_D)
        left(dr, (w * 0.26, h * 0.16), "D", F(h * 0.72), (228, 236, 224))
        dr.rectangle([w * 0.30, h * 0.06, w * 0.34, h * 0.14], fill=(200, 212, 196))
        dr.rectangle([w * 0.38, h * 0.06, w * 0.44, h * 0.14], fill=(200, 212, 196))
        dr.rectangle([0, h * 0.90, w, h], fill=LIME)
    A.frame("dplate", cell(0, 2), 0.9, _dplate)

    # ------------------------------------------------- 1,2 lime wing L ------
    def _lime_l(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=LIME)
        dr.rectangle([0, 0, w * 0.02, h], fill=LIME_D)
        left(dr, (w * 0.09, h * 0.14), "U", F(h * 0.32), (16, 20, 14))
        left(dr, (w * 0.09, h * 0.60), "S", F(h * 0.32), (16, 20, 14))
        left(dr, (w * 0.63, h * 0.17), "E", F(h * 0.19), (16, 20, 14))
        left(dr, (w * 0.63, h * 0.66), "C", F(h * 0.19), (16, 20, 14))
        dr.rectangle([0, h * 0.475, w, h * 0.505], fill=(16, 20, 14))
        dr.rectangle([w * 0.55, 0, w * 0.575, h], fill=(16, 20, 14))
        dr.rectangle([0, 0, w, h * 0.02], fill=(16, 20, 14))
        dr.rectangle([0, h * 0.98, w, h], fill=(16, 20, 14))
    A.frame("lime_l", cell(1, 2), 1.35, _lime_l)

    def _lime_r(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=LIME)
        dr.rectangle([w * 0.98, 0, w, h], fill=LIME_D)
        left(dr, (w * 0.60, h * 0.14), "E", F(h * 0.32), (16, 20, 14))
        left(dr, (w * 0.60, h * 0.60), "C", F(h * 0.32), (16, 20, 14))
        left(dr, (w * 0.11, h * 0.17), "U", F(h * 0.19), (16, 20, 14))
        left(dr, (w * 0.11, h * 0.66), "S", F(h * 0.19), (16, 20, 14))
        dr.rectangle([0, h * 0.475, w, h * 0.505], fill=(16, 20, 14))
        dr.rectangle([w * 0.425, 0, w * 0.450, h], fill=(16, 20, 14))
        dr.rectangle([0, 0, w, h * 0.02], fill=(16, 20, 14))
        dr.rectangle([0, h * 0.98, w, h], fill=(16, 20, 14))
    A.frame("lime_r", cell(2, 2), 1.35, _lime_r)

    # ------------------------------------------------- 3,2 C-1 / C-4 --------
    def _c1(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=LIME)
        left(dr, (w * 0.06, h * 0.06), "C-1", F(h * 0.56), (16, 20, 14))
        left(dr, (w * 0.08, h * 0.66), "chg.", F(h * 0.24, mono=True), (40, 48, 34))
        dr.rectangle([w * 0.06, h * 0.94, w * 0.94, h * 0.97], fill=(16, 20, 14))
    A.frame("c1", cell(3, 2), 2.0, _c1)

    def _c4(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=LIME)
        left(dr, (w * 0.06, h * 0.06), "C-4", F(h * 0.56), (16, 20, 14))
        left(dr, (w * 0.08, h * 0.66), "DIV.", F(h * 0.24, mono=True), (40, 48, 34))
        dr.rectangle([w * 0.06, h * 0.94, w * 0.94, h * 0.97], fill=(16, 20, 14))
    A.frame("c4", cell(4, 2), 2.0, _c4)

    # ------------------------------------------------- 5,2 pack chevrons ----
    def _packchev(art, dr, w, h):
        # chartreuse field with black chevrons pointing in, black hazard below
        dr.rectangle([0, 0, w, h], fill=LIME)
        cy0, cy1 = h * 0.05, h * 0.70
        for i in range(4):
            x0 = w * (0.03 + i * 0.115)
            dr.polygon([(x0, cy0), (x0 + w * 0.070, cy0), (x0 + w * 0.150, cy1),
                        (x0 + w * 0.080, cy1)], fill=(14, 16, 12))
        for i in range(1):
            x1 = w * 0.985
            dr.polygon([(x1, cy0), (x1 - w * 0.070, cy0), (x1 - w * 0.150, cy1),
                        (x1 - w * 0.080, cy1)], fill=(14, 16, 12))
        hazard(dr, [0, h * 0.76, w, h], (14, 16, 12), LIME, h * 0.12)
    A.frame("packchev", cell(5, 2), 1.25, _packchev)

    def _hazard(art, dr, w, h):
        hazard(dr, [0, 0, w, h], (14, 16, 12), HAZ, h * 0.34)
    A.frame("hazard", cell(6, 2), 2.4, _hazard)

    def _n257(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=LIME)
        left(dr, (w * 0.04, h * 0.08), "257", F(h * 0.66), (16, 20, 14))
        dr.rectangle([w * 0.04, h * 0.88, w * 0.96, h * 0.93], fill=(16, 20, 14))
        for i in range(2):
            dr.rectangle([w * (0.06 + i * 0.07), h * 0.54, w * (0.10 + i * 0.07), h * 0.60],
                         fill=(16, 20, 14))
    A.frame("n257", cell(7, 2), 2.2, _n257)

    # ------------------------------------------------- 0,3 pack side ---------
    def _pside(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=LIME)
        dr.rectangle([0, h * 0.62, w, h], fill=(16, 20, 14))
        left(dr, (w * 0.06, h * 0.08), "3", F(h * 0.46), (16, 20, 14))
        left(dr, (w * 0.62, h * 0.08), "U", F(h * 0.46), (16, 20, 14))
        left(dr, (w * 0.06, h * 0.68), "UESC", F(h * 0.26), (200, 204, 96))
    A.frame("pside", cell(0, 3), 1.6, _pside)

    # ------------------------------------------------- 1,3 / 2,3 / 3,3 N ----
    for idx, (nm, txt) in enumerate((("n3", "N3"), ("n4", "N4"), ("n6", "N-6"))):
        def _n(art, dr, w, h, txt=txt):
            dr.rectangle([0, 0, w, h], fill=GREEN)
            center(dr, (w * 0.5, h * 0.52), txt, F(min(w, h) * 0.52), (174, 188, 170))
        A.frame(nm, cell(1 + idx, 3), 1.5, _n)

    # ------------------------------------------------- 4,3 AIO vertical ------
    A.frame("aio", cell(4, 3), 0.34, _vtext("AIO//4b3", mono=True, size_frac=0.26))

    # ------------------------------------------------- 5,3 QR back plate -----
    def _qr_big(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(104, 122, 100))
        dr.rectangle([0, 0, w, h * 0.03], fill=(140, 156, 134))
        qr(dr, w * 0.08, h * 0.06, w * 0.84, (178, 190, 174), (104, 122, 100), 21, seed=41)
        dr.rectangle([w * 0.04, h * 0.90, w * 0.16, h * 0.97], fill=LIME)
        dr.rectangle([w * 0.84, h * 0.90, w * 0.96, h * 0.97], fill=LIME)
    A.frame("qr_big", cell(5, 3), 1.1, _qr_big)

    def _qr_plate(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(26, 44, 33))
        qr(dr, w * 0.06, h * 0.06, w * 0.88, (178, 190, 174), (26, 44, 33), 23, seed=9)
    A.frame("qr_plate", cell(6, 3), 1.0, _qr_plate)

    # ------------------------------------------------- 7,3 boot cross --------
    def _bootx(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREY)
        dr.rectangle([0, h * 0.94, w, h], fill=(150, 158, 160))
        dr.rectangle([w * 0.44, h * 0.06, w * 0.56, h * 0.94], fill=(26, 32, 28))
        dr.rectangle([w * 0.06, h * 0.44, w * 0.94, h * 0.56], fill=(26, 32, 28))
        dr.rectangle([w * 0.06, h * 0.06, w * 0.20, h * 0.10], fill=(120, 128, 128))
    A.frame("bootx", cell(7, 3), 1.0, _bootx)

    # ------------------------------------------------- 0,4 H1 forearm --------
    def _h1(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        left(dr, (w * 0.06, h * 0.06), "H1", F(h * 0.30), (170, 184, 166))
        cx, cy, r = w * 0.30, h * 0.68, h * 0.18
        dr.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(180, 196, 176),
                   width=max(2, int(h * 0.04)))
        left(dr, (w * 0.56, h * 0.52), "0x4", F(h * 0.14, mono=True), (140, 162, 138))
    A.frame("h1", cell(0, 4), 1.2, _h1)

    # ------------------------------------------------- 1,4 farc -------------
    def _farc(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        left(dr, (w * 0.04, h * 0.14), "UESC", F(h * 0.60), (174, 188, 170),
             tracking=h * 0.03)
        dr.rectangle([w * 0.04, h * 0.80, w * 0.60, h * 0.86], fill=(120, 142, 118))
    A.frame("farc", cell(1, 4), 2.8, _farc)

    # ------------------------------------------------- 2,4 lamp -------------
    def _lamp(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREY)
        dr.rectangle([0, 0, w, h * 0.02], fill=(206, 212, 212))
        left(dr, (w * 0.06, h * 0.10), "UESC", F(h * 0.26), (24, 28, 24))
        cx, cy, r = w * 0.52, h * 0.64, h * 0.24
        for a in range(8):
            ca, sa = math.cos(a * math.pi / 4), math.sin(a * math.pi / 4)
            dr.line([(cx + ca * r * 0.2, cy + sa * r * 0.2), (cx + ca * r, cy + sa * r)],
                    fill=(24, 28, 24), width=max(2, int(h * 0.03)))
        dr.rectangle([w * 0.06, h * 0.86, w * 0.40, h * 0.92], fill=(24, 28, 24))
    A.frame("lamp", cell(2, 4), 1.0, _lamp)

    # ------------------------------------------------- 3,4 screen -----------
    def _screen(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(6, 12, 8))
        dr.rectangle([0, 0, w, h], outline=(40, 70, 46), width=3)
        for i, t in enumerate(["root> bit.city", "cowl.link ok", "chg 04 div 02",
                               "seal active"]):
            left(dr, (w * 0.05, h * 0.10 + i * h * 0.14), t, F(h * 0.10, mono=True),
                 (110, 226, 116) if i % 2 == 0 else (60, 150, 84))
        for i in range(9):
            dr.rectangle([w * (0.06 + i * 0.10), h * 0.80,
                          w * (0.10 + i * 0.10), h * (0.84 + (i % 3) * 0.04)],
                         fill=(90, 200, 100))

    def _screen_g(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(0, 10, 4))
        for i, t in enumerate(["root> bit.city", "cowl.link ok", "chg 04 div 02",
                               "seal active"]):
            left(dr, (w * 0.05, h * 0.10 + i * h * 0.14), t, F(h * 0.10, mono=True),
                 (120, 255, 130) if i % 2 == 0 else (60, 190, 100))
        for i in range(9):
            dr.rectangle([w * (0.06 + i * 0.10), h * 0.80,
                          w * (0.10 + i * 0.10), h * (0.84 + (i % 3) * 0.04)],
                         fill=(90, 220, 100))
    A.frame("screen", cell(3, 4), 1.5, _screen, _screen_g)

    # ------------------------------------------------- 4,4 lens -------------
    def _lens(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=SAGE)
        cx, cy = w * 0.5, h * 0.46
        for r, col in ((h * 0.34, (32, 44, 38)), (h * 0.26, (14, 20, 17)),
                       (h * 0.16, (44, 68, 56)), (h * 0.07, (140, 176, 152))):
            dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)
        left(dr, (w * 0.08, h * 0.84), "UESC", F(h * 0.10, mono=True), (60, 76, 56))
    A.frame("lens", cell(4, 4), 1.0, _lens)

    def _uescring(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(104, 122, 100))
        dr.rectangle([0, 0, w, h * 0.03], fill=(140, 156, 134))
        cx, cy, r = w * 0.5, h * 0.42, h * 0.26
        dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(16, 22, 18))
        dr.ellipse([cx - r * 0.62, cy - r * 0.62, cx + r * 0.62, cy + r * 0.62],
                   fill=(44, 66, 54))
        dr.ellipse([cx - r * 0.22, cy - r * 0.22, cx + r * 0.22, cy + r * 0.22],
                   fill=(150, 176, 154))
        left(dr, (w * 0.08, h * 0.72), "UESC", F(h * 0.16), (30, 38, 30))
        dr.rectangle([w * 0.08, h * 0.90, w * 0.44, h * 0.94], fill=(30, 38, 30))
    A.frame("uescring", cell(6, 4), 1.0, _uescring)

    # ------------------------------------------------- 5,4 slash ------------
    def _slash(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        for i in range(3):
            x = w * (0.10 + i * 0.24)
            dr.polygon([(x, h * 0.14), (x + w * 0.12, h * 0.14),
                        (x + w * 0.22, h * 0.86), (x + w * 0.10, h * 0.86)],
                       fill=(174, 188, 170))
    A.frame("slash", cell(5, 4), 1.6, _slash)

    # ------------------------------------------------- 6,4 plus ------------
    def _plus(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        dr.rectangle([w * 0.42, h * 0.06, w * 0.58, h * 0.94], fill=(174, 188, 170))
        dr.rectangle([w * 0.06, h * 0.42, w * 0.94, h * 0.58], fill=(174, 188, 170))
    A.frame("plus", cell(6, 4), 1.0, _plus)

    def _scross(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        dr.rectangle([w * 0.46, h * 0.04, w * 0.54, h * 0.96], fill=(172, 186, 168))
        dr.rectangle([w * 0.04, h * 0.46, w * 0.96, h * 0.54], fill=(172, 186, 168))
    A.frame("scross", cell(7, 4), 1.0, _scross)

    # ------------------------------------------------- 0,5 uscs vertical ----
    A.frame("uscs", cell(0, 5), 0.36, _vtext("USC", size_frac=0.52))

    # ------------------------------------------------- 1,5 ident -----------
    def _ident(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_D)
        dr.rectangle([0, 0, w * 0.05, h], fill=LIME)
        left(dr, (w * 0.10, h * 0.16), "NM-03", F(h * 0.40), (178, 190, 174))
        left(dr, (w * 0.10, h * 0.62), "//RUNNER", F(h * 0.13, mono=True), LIME)
        left(dr, (w * 0.10, h * 0.80), "UESC 04", F(h * 0.12, mono=True), (150, 170, 150))
    A.frame("ident", cell(1, 5), 1.2, _ident)

    # ------------------------------------------------- 2,5 S plate ----------
    def _splate(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=SAGE)
        dr.rectangle([w * 0.08, h * 0.08, w * 0.92, h * 0.92], outline=(182, 194, 178),
                     width=max(3, int(w * 0.03)))
        dr.rectangle([w * 0.22, h * 0.22, w * 0.78, h * 0.30], fill=(182, 194, 178))
        dr.rectangle([w * 0.22, h * 0.70, w * 0.78, h * 0.78], fill=(182, 194, 178))
    A.frame("splate", cell(2, 5), 1.0, _splate)

    # ------------------------------------------------- 3,5 vent -------------
    def _vent(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=(18, 24, 19))
        for i in range(5):
            dr.rectangle([w * 0.06, h * (0.08 + i * 0.18), w * 0.94,
                          h * (0.16 + i * 0.18)], fill=(62, 74, 60))
    A.frame("vent", cell(3, 5), 1.4, _vent)

    # ------------------------------------------------- 4,5 glyph3 legacy ----
    def _glyph3(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        cx, cy = w * 0.5, h * 0.5
        for yy, hw in ((-62, 46), (-8, 58), (50, 52)):
            dr.rectangle([cx - hw, cy + yy - 11, cx + hw, cy + yy + 11], fill=(170, 184, 166))
        dr.rectangle([cx - 11, cy - 72, cx + 11, cy + 66], fill=(170, 184, 166))
        dr.rectangle([cx - 46, cy + 30, cx - 18, cy + 46], fill=(170, 184, 166))
    A.frame("glyph3", cell(4, 5), 1.0, _glyph3)

    # ------------------------------------------------- 5,5 tendril port -----
    def _port(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN_D)
        left(dr, (w * 0.06, h * 0.10), "TND", F(h * 0.34), (174, 188, 170))
        left(dr, (w * 0.06, h * 0.48), "//L", F(h * 0.26), (174, 188, 170))
        for i in range(3):
            dr.rectangle([w * 0.56, h * (0.20 + i * 0.22), w * 0.92, h * (0.30 + i * 0.22)],
                         fill=(150, 172, 148))
    A.frame("port", cell(5, 5), 1.3, _port)

    # ------------------------------------------------- 6,5 femur checks -----
    def _checks(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREY_D)
        for yy in range(6):
            for xx in range(6):
                if (xx + yy) % 2:
                    dr.rectangle([w * 0.06 + xx * w * 0.15, h * 0.06 + yy * h * 0.15,
                                  w * 0.06 + (xx + 1) * w * 0.15, h * 0.06 + (yy + 1) * h * 0.15],
                                 fill=(28, 34, 30) if (xx * 7 + yy) % 3 else (140, 148, 144))
    A.frame("checks", cell(6, 5), 1.0, _checks)

    # ------------------------------------------------- 7,5 ink --------------
    A.add("ink", cell(7, 5))
    d.rectangle(cell(7, 5), fill=INK2)

    A.save("nm_prints", 1.0)
    return A.rects


def _vtext(text, mono=False, size_frac=0.5):
    """Panel painter for vertical (top-to-bottom) lettering."""
    def paint(art, dr, w, h):
        dr.rectangle([0, 0, w, h], fill=GREEN)
        tmp = Image.new("RGB", (h, w), GREEN)
        td = ImageDraw.Draw(tmp)
        left(td, (8, int(w * 0.05)), text, F(int(w * size_frac), mono=mono), (168, 182, 164))
        art.paste(tmp.rotate(-90, expand=True).resize((w, h), Image.LANCZOS), (0, 0))
    return paint


if __name__ == "__main__":
    character_atlas()
