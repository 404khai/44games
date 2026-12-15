"""Print / screen atlases for the NEUROMANCER character and his two devices.

Runs in plain python3 (PIL only, no numpy, no Blender):

    python3 art/scripts/neuromancer/nm_textures.py

Writes into art/textures/neuromancer/:
  nm_prints.png        character print atlas (opaque ink, style guide §5)
  nm_prints_glow.png   the emissive half of the same atlas (black everywhere else)
  nm_rects.json        panel name -> UV rect, for both atlases (same layout)
  nm_deck.png          both devices: terminal, clock, 22 C readout, IBIT23 bar,
                       sysinfo fold-out, QR pad, key legends, hazard, gold traces
  nm_deck_glow.png     emissive pass of the device atlas
  nm_deck_rects.json

Typefaces are the project's own OFL faces (game/assets/ui/fonts) so world
lettering matches the UI exactly: Saira ExtraCondensed for display, Space Mono
for microtext.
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

# ---------------------------------------------------------------- palette ---
INK = (10, 11, 13)
GRAPHITE = (28, 30, 33)
GUNMETAL = (52, 56, 61)
STEEL = (142, 148, 153)
BONE = (230, 232, 227)
PLATE = (201, 206, 212)
PLATE_D = (155, 162, 169)
VIOLET = (122, 44, 255)
VIOLET_D = (78, 20, 190)
AMBER = (242, 179, 61)
AMBER_HI = (255, 216, 130)
CYAN = (34, 224, 214)
ORANGE = (255, 106, 26)
HAZARD = (255, 210, 31)
RED = (255, 42, 61)


def F(size, weight="bold", mono=False):
    if mono:
        name = "SpaceMono-Bold.ttf" if weight == "bold" else "SpaceMono-Regular.ttf"
    else:
        name = {"bold": "SairaExtraCondensed-Bold.ttf",
                "semi": "SairaExtraCondensed-SemiBold.ttf"}.get(weight, "SairaExtraCondensed-Bold.ttf")
    return ImageFont.truetype(os.path.join(FONTS, name), size)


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


def scan(d, box, colour, period=3, alpha=42):
    x0, y0, x1, y1 = box
    layer = Image.new("RGBA", (x1 - x0, y1 - y0), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for y in range(0, y1 - y0, period):
        ld.rectangle([0, y, x1 - x0, y], fill=colour + (alpha,))
    return layer, (x0, y0)


def weave(d, box, base, line, cell=6):
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=base)
    for y in range(y0, y1, cell):
        for x in range(x0, x1, cell):
            o = cell // 2 if ((x // cell) + (y // cell)) % 2 else 0
            d.line([(x + o, y), (x + o + cell - 2, y)], fill=line, width=1)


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

    def glow_from(self, box, factor=0.5):
        """Copy a drawn region into the glow pass so lit panels actually emit."""
        crop = self.img.crop(box).point(lambda v: min(255, int(v * factor)))
        self.glow.paste(crop, (box[0], box[1]))

    def save(self, stem, glow_strength=1.0):
        self.img.save(os.path.join(OUT, stem + ".png"))
        g = self.glow.point(lambda v: min(255, int(v * glow_strength)))
        g.save(os.path.join(OUT, stem + "_glow.png"))
        json.dump(self.rects, open(os.path.join(OUT, stem + "_rects.json"), "w"), indent=1,
                  sort_keys=True)
        print("atlas %-18s %dx%d  %d panels" % (stem, self.w, self.h, len(self.rects)))


def character_atlas():
    """8x8 grid of 256 px print panels: the runner's stencils, glyphs and QR plates.

    Lettering reproduced exactly from references/neuromancer.jpeg: R-S, UESC, UEST,
    K / K1S, N1 / N3 / N4 / N-6, ATD://443, C-1 / C-4, chg., Div., D. Panel
    backgrounds match the plate they sit on so a printed quad reads as paint."""
    A = Atlas(2048, 2048)
    C = 256
    d, g = A.d, A.g
    GREEN = (36, 61, 46)          # plate green the labels sit on
    GREEN_D = (16, 26, 20)
    SAGE = (143, 160, 138)        # pale green-grey glyph plates
    GREY = (126, 134, 139)        # boot / instep grey
    LIME = (201, 204, 110)        # faction chartreuse pack
    HAZ = (255, 210, 31)          # hazard yellow
    KHAKI = (91, 104, 74)         # helmet crown
    RED = (250, 44, 58)
    INK2 = (10, 17, 13)

    def cell(col, row):
        return (col * C, row * C, (col + 1) * C, (row + 1) * C)

    def glyph_pi(dr, x, y, s, fill, w=16):
        """The UESC 'T' with serif flicks (the mark on chest, shoulders, thighs)."""
        dr.rectangle([x - s, y - s * 0.55, x + s, y - s * 0.55 + w], fill=fill)
        dr.rectangle([x - w / 2, y - s * 0.55, x + w / 2, y + s * 0.75], fill=fill)
        dr.rectangle([x - s, y - s * 0.12, x - s + w * 1.4, y + s * 0.18], fill=fill)
        dr.rectangle([x + s - w * 1.4, y - s * 0.12, x + s, y + s * 0.18], fill=fill)

    # -- 0,0 face glyph: red mark on a pitch plate (emissive) ---------------
    b = A.add("face", cell(0, 0))
    d.rectangle(b, fill=INK2)
    d.rectangle([b[0] + 16, b[1] + 16, b[2] - 16, b[3] - 16], outline=(40, 30, 30), width=4)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    for i, (yy, hw) in enumerate(((-52, 40), (-6, 52), (44, 46))):
        d.rectangle([cx - hw, cy + yy - 8, cx + hw, cy + yy + 8], fill=RED)
    d.rectangle([cx - 9, cy - 62, cx + 9, cy + 58], fill=RED)
    d.rectangle([cx - 40, cy + 26, cx - 16, cy + 40], fill=RED)
    g.rectangle(b, fill=(0, 0, 0))
    for i, (yy, hw) in enumerate(((-52, 40), (-6, 52), (44, 46))):
        g.rectangle([cx - hw, cy + yy - 9, cx + hw, cy + yy + 9], fill=(255, 70, 52))
    g.rectangle([cx - 10, cy - 62, cx + 10, cy + 58], fill=(255, 70, 52))
    g.rectangle([cx - 40, cy + 26, cx - 16, cy + 40], fill=(255, 70, 52))

    # -- 1,0 helmet crown: khaki cap with N/G stencil ----------------------
    b = A.add("crown", cell(1, 0))
    d.rectangle(b, fill=KHAKI)
    d.rectangle([b[0], b[1], b[2], b[1] + 26], fill=(70, 82, 58))
    left(d, (b[0] + 30, b[1] + 52), "N/G.", F(64), (222, 228, 216))
    left(d, (b[0] + 30, b[1] + 138), "UESC-04", F(30, mono=True), (60, 72, 50))
    d.rectangle([b[0] + 22, b[1] + 186, b[2] - 22, b[1] + 192], fill=(60, 72, 50))

    # -- 2,0 UEST helmet side ----------------------------------------------
    b = A.add("uest", cell(2, 0))
    d.rectangle(b, fill=GREEN)
    left(d, (b[0] + 18, b[1] + 84), "UEST", F(70), (226, 232, 222))
    left(d, (b[0] + 20, b[1] + 168), "+ // 04", F(26, mono=True), (150, 170, 150))

    # -- 3,0 K1S helmet side -----------------------------------------------
    b = A.add("k1s", cell(3, 0))
    d.rectangle(b, fill=KHAKI)
    left(d, (b[0] + 16, b[1] + 60), "K", F(96), (226, 232, 222))
    left(d, (b[0] + 106, b[1] + 104), "K1S", F(46), (48, 58, 40))
    barcode(d, b[0] + 18, b[1] + 196, C - 40, 30, (48, 58, 40), seed=6)

    # -- 4,0 chest 'T' glyph plate (pale) ----------------------------------
    b = A.add("tplate", cell(4, 0))
    d.rectangle(b, fill=SAGE)
    glyph_pi(d, (b[0] + b[2]) / 2, (b[1] + b[3]) / 2 - 6, 62, (238, 242, 236))
    d.rectangle([b[0], b[3] - 22, b[2], b[3]], fill=(120, 136, 116))

    # -- 5,0 roundel: light plate with the UESC cross ----------------------
    b = A.add("roundel", cell(5, 0))
    d.rectangle(b, fill=GREY)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    d.rectangle([cx - 74, cy - 12, cx + 74, cy + 12], fill=(232, 238, 232))
    d.rectangle([cx - 12, cy - 74, cx + 12, cy + 74], fill=(232, 238, 232))
    d.rectangle([cx - 74, cy - 12, cx + 74, cy + 12], outline=(150, 165, 150), width=3)
    d.rectangle([b[0] + 12, b[1] + 12, b[2] - 12, b[1] + 30], fill=(176, 188, 174))
    left(d, (b[0] + 16, b[1] + 40), "UESC", F(34, mono=True), (90, 108, 88))

    # -- 6,0 triple slash --------------------------------------------------
    b = A.add("slash", cell(6, 0))
    d.rectangle(b, fill=GREEN)
    for i in range(3):
        x = b[0] + 54 + i * 58
        d.polygon([(x, b[1] + 48), (x + 30, b[1] + 48), (x + 58, b[3] - 48),
                   (x + 28, b[3] - 48)], fill=(234, 240, 232))

    # -- 7,0 R-S band ------------------------------------------------------
    b = A.add("rs", cell(7, 0))
    d.rectangle(b, fill=(46, 74, 56))
    left(d, (b[0] + 14, b[1] + 60), "R", F(120), (236, 242, 234))
    d.rectangle([b[0] + 92, b[1] + 128, b[0] + 160, b[1] + 142], fill=(236, 242, 234))
    left(d, (b[0] + 168, b[1] + 60), "S", F(120), (236, 242, 234))
    left(d, (b[0] + 152, b[1] + 190), "UESC", F(30, mono=True), (206, 220, 206))

    # -- 0,1 D plate -------------------------------------------------------
    b = A.add("dplate", cell(0, 1))
    d.rectangle(b, fill=(22, 32, 25))
    left(d, (b[0] + 74, b[1] + 78), "D", F(120), (226, 232, 222))
    d.rectangle([b[0] + 22, b[1] + 216, b[2] - 22, b[1] + 220], fill=LIME)

    # -- 1,1 lime U/E/S/C cross panel --------------------------------------
    b = A.add("lime_cross", cell(1, 1))
    d.rectangle(b, fill=LIME)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    d.rectangle([b[0] + 8, cy - 3, b[2] - 8, cy + 3], fill=(20, 24, 18))
    d.rectangle([cx - 3, b[1] + 8, cx + 3, b[3] - 8], fill=(20, 24, 18))
    for t, (dx, dy) in (("U", (-0.5, -0.29)), ("E", (0.5, -0.29)),
                        ("S", (-0.5, 0.29)), ("C", (0.5, 0.29))):
        center(d, (cx + dx * 118, cy + dy * 100), t, F(56), (18, 22, 16))

    # -- 2,1 chevron band --------------------------------------------------
    b = A.add("chev", cell(2, 1))
    d.rectangle(b, fill=(10, 11, 13))
    for i in range(4):
        x = b[0] + 10 + i * 62
        d.polygon([(x, b[1] + 60), (x + 26, b[1] + 60), (x + 62, b[1] + 128),
                   (x + 26, b[1] + 196), (x, b[1] + 196), (x + 36, b[1] + 128)], fill=HAZ)

    # -- 3,1 C-1 / C-4 tags ------------------------------------------------
    b = A.add("c1", cell(3, 1))
    d.rectangle(b, fill=LIME)
    left(d, (b[0] + 16, b[1] + 40), "C-1", F(84), (18, 22, 16))
    left(d, (b[0] + 18, b[1] + 140), "chg.", F(30, mono=True), (40, 48, 34))
    b = A.add("c4", cell(4, 1))
    d.rectangle(b, fill=LIME)
    left(d, (b[0] + 16, b[1] + 40), "C-4", F(84), (18, 22, 16))
    left(d, (b[0] + 18, b[1] + 140), "Div.", F(30, mono=True), (40, 48, 34))

    # -- 5,1 QR pair on a dark green side panel ----------------------------
    b = A.add("qr_two", cell(5, 1))
    d.rectangle(b, fill=(30, 52, 38))
    d.rectangle([b[0] + 10, b[1] + 10, b[2] - 10, b[3] - 10], outline=(58, 86, 66), width=3)
    qr(d, b[0] + 26, b[1] + 30, 86, (236, 242, 234), (30, 52, 38), 17, seed=41)
    qr(d, b[0] + 146, b[1] + 128, 86, (236, 242, 234), (30, 52, 38), 17, seed=43)
    d.rectangle([b[0] + 132, b[1] + 44, b[0] + 140, b[1] + 96], fill=(236, 242, 234))
    d.rectangle([b[0] + 106, b[1] + 66, b[0] + 166, b[1] + 74], fill=(236, 242, 234))
    for yy in (b[1] + 22, b[3] - 46):
        d.rectangle([b[0] + 10, yy, b[0] + 34, yy + 24], fill=LIME)

    # -- 6,1 lens panel ----------------------------------------------------
    b = A.add("lens", cell(6, 1))
    d.rectangle(b, fill=SAGE)
    cx, cy = (b[0] + b[2]) / 2, b[1] + 96
    d.ellipse([cx - 46, cy - 46, cx + 46, cy + 46], fill=(26, 34, 30))
    d.ellipse([cx - 30, cy - 30, cx + 30, cy + 30], fill=(10, 14, 12))
    d.ellipse([cx - 18, cy - 18, cx + 18, cy + 18], fill=(40, 62, 52))
    d.ellipse([cx - 8, cy - 12, cx + 4, cy], fill=(120, 150, 130))
    left(d, (b[0] + 24, b[1] + 162), "UESC", F(38, mono=True), (54, 66, 50))
    for xx in (b[0] + 12, b[2] - 36):
        d.rectangle([xx, b[3] - 40, xx + 24, b[3] - 14], fill=LIME)

    # -- 7,1 N labels ------------------------------------------------------
    for idx, (name, txt) in enumerate((("n1", "N1"), ("n3", "N3"), ("n4", "N4"), ("n6", "N-6"))):
        col, row = idx % 4, 2 + idx // 4
        b = A.add(name, cell(col, row))
        d.rectangle(b, fill=GREEN)
        left(d, (b[0] + 16, b[1] + 92), txt, F(84), (226, 232, 222))

    # -- 4,2 ATD microtext vertical ---------------------------------------
    b = A.add("atd", cell(4, 2))
    d.rectangle(b, fill=GREEN)
    img = Image.new("RGB", (b[2] - b[0], b[3] - b[1]), GREEN)
    idr = ImageDraw.Draw(img)
    idr.text((14, 40), "ATD://443", font=F(42, mono=True), fill=(226, 232, 222))
    img = img.rotate(90, expand=True)
    A.img.paste(img, (b[0] + 92, b[1] + 22))
    A.rects["atd"] = [b[0] / A.w, 1 - b[3] / A.h, b[2] / A.w, 1 - b[1] / A.h]

    # -- 5,2 boot cross ----------------------------------------------------
    b = A.add("bootx", cell(5, 2))
    d.rectangle(b, fill=GREY)
    d.rectangle([b[0] + 12, b[1] + 118, b[2] - 12, b[1] + 130], fill=(30, 38, 32))
    d.rectangle([b[0] + 118, b[1] + 12, b[0] + 130, b[3] - 12], fill=(30, 38, 32))
    d.rectangle([b[0], b[3] - 26, b[2], b[3]], fill=(168, 178, 176))

    # -- 6,2 pixel checker -------------------------------------------------
    b = A.add("checks", cell(6, 2))
    d.rectangle(b, fill=GREY)
    for yy in range(6):
        for xx in range(6):
            if (xx + yy) % 2:
                d.rectangle([b[0] + 24 + xx * 34, b[1] + 24 + yy * 34,
                             b[0] + 58 + xx * 34, b[1] + 58 + yy * 34],
                            fill=(28, 34, 30) if (xx * 7 + yy) % 3 else (120, 128, 124))

    # -- 7,2 USC vertical arm lettering ------------------------------------
    b = A.add("uscs", cell(7, 2))
    d.rectangle(b, fill=GREEN)
    img = Image.new("RGB", (b[2] - b[0], b[3] - b[1]), GREEN)
    idr = ImageDraw.Draw(img)
    idr.text((18, 60), "USC", font=F(88), fill=(226, 232, 222))
    img = img.rotate(90, expand=True)
    A.img.paste(img, (b[0] + 70, b[1] + 20))
    A.rects["uscs"] = [b[0] / A.w, 1 - b[3] / A.h, b[2] / A.w, 1 - b[1] / A.h]

    # -- 0,3 microtext block ----------------------------------------------
    b = A.add("micro", cell(0, 3))
    d.rectangle(b, fill=GREEN)
    for i, t in enumerate(["//nm3.0041", "seal ok", "chg. 04", "Div. 02", "atd active",
                           "grid relay", "cowl.link", "r-s band"]):
        left(d, (b[0] + 12, b[1] + 12 + i * 29), t, F(20, mono=True),
             (226, 232, 222) if i % 3 == 0 else (150, 170, 150))

    # -- 1,3 hazard stripes ------------------------------------------------
    b = A.add("hazard", cell(1, 3))
    hazard(d, b, (10, 11, 13), HAZ, 44)

    # -- 2,3 white plus on green ------------------------------------------
    b = A.add("plus", cell(2, 3))
    d.rectangle(b, fill=GREEN)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    d.rectangle([cx - 60, cy - 9, cx + 60, cy + 9], fill=(226, 232, 222))
    d.rectangle([cx - 9, cy - 60, cx + 9, cy + 60], fill=(226, 232, 222))

    # -- 3,3 black QR plate (big, for the thigh) ---------------------------
    b = A.add("qr_plate", cell(3, 3))
    d.rectangle(b, fill=(26, 44, 33))
    qr(d, b[0] + 16, b[1] + 16, 224, (232, 238, 230), (26, 44, 33), 23, seed=9)

    # -- 4,3 ident (character select code) --------------------------------
    b = A.add("ident", cell(4, 3))
    d.rectangle(b, fill=GREEN_D)
    d.rectangle([b[0], b[1], b[0] + 12, b[3]], fill=LIME)
    left(d, (b[0] + 30, b[1] + 52), "NM-03", F(84), (232, 238, 230))
    left(d, (b[0] + 32, b[1] + 146), "//RUNNER", F(28, mono=True), LIME)
    left(d, (b[0] + 32, b[1] + 200), "UESC 04", F(24, mono=True), (150, 170, 150))

    # -- 5,3 S glyph (thigh mark) -----------------------------------------
    b = A.add("splate", cell(5, 3))
    d.rectangle(b, fill=SAGE)
    d.rectangle([b[0] + 26, b[1] + 26, b[2] - 26, b[3] - 26], outline=(236, 242, 234), width=10)
    d.rectangle([b[0] + 60, b[1] + 60, b[2] - 60, b[1] + 78], fill=(236, 242, 234))
    d.rectangle([b[0] + 60, b[3] - 78, b[2] - 60, b[3] - 60], fill=(236, 242, 234))

    # -- 6,3 pack lid vent -------------------------------------------------
    b = A.add("vent", cell(6, 3))
    d.rectangle(b, fill=(20, 26, 20))
    for i in range(5):
        d.rectangle([b[0] + 18, b[1] + 26 + i * 42, b[2] - 18, b[1] + 52 + i * 42],
                    fill=(64, 74, 60))

    # -- 0,4 chest lower band: ESC + S roundel -----------------------------
    b = A.add("esc", cell(0, 4))
    d.rectangle(b, fill=GREEN)
    left(d, (b[0] + 22, b[1] + 78), "ESC", F(96), (226, 232, 222))
    d.ellipse([b[0] + 150, b[1] + 62, b[0] + 238, b[1] + 150], outline=(226, 232, 222), width=9)
    center(d, (b[0] + 194, b[1] + 100), "S", F(56), (226, 232, 222))

    # -- 1,4 big central chest glyph (three-bar mark, pale on plate) -------
    b = A.add("glyph3", cell(1, 4))
    d.rectangle(b, fill=GREEN)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    for yy, hw in ((-62, 46), (-8, 58), (50, 52)):
        d.rectangle([cx - hw, cy + yy - 11, cx + hw, cy + yy + 11], fill=(226, 232, 216))
    d.rectangle([cx - 11, cy - 72, cx + 11, cy + 66], fill=(226, 232, 216))
    d.rectangle([cx - 46, cy + 30, cx - 18, cy + 46], fill=(226, 232, 216))

    # -- 2,4 forearm terminal screen --------------------------------------
    b = A.add("screen", cell(2, 4))
    d.rectangle(b, fill=(8, 12, 9))
    for i, t in enumerate(["root> bit.city", "cowl.link  ok", "chg 04  div 02", "seal active"]):
        left(d, (b[0] + 14, b[1] + 26 + i * 50), t, F(28, mono=True),
             (96, 210, 108) if i % 2 == 0 else (60, 140, 80))

    # -- 7,3 ink -----------------------------------------------------------
    b = A.add("ink", cell(7, 3))
    d.rectangle(b, fill=INK2)

    A.save("nm_prints", 1.0)
    return A.rects


# ================================================================ deck atlas =
def deck_atlas():
    """2048x1536 device atlas shared by the cyberdeck and the tablet.

    Everything the references show: the green FSOCIETY terminal, the amber
    18:07 clock module, the green 22 C readout, the IBIT23 name bar, the sysinfo
    fold-out screen, the orange QR pad, hazard chevrons, amber key legends.
    """
    A = Atlas(2048, 1536)
    d, g = A.d, A.g
    GREEN_T = (126, 226, 122)
    GREEN_D = (24, 74, 40)
    AMBER_T = (242, 168, 52)
    GOLD = (232, 196, 46)

    # ---- main screen: green terminal, gold eye logo, FSOCIETY -------------
    b = A.add("main", (0, 0, 1024, 760))
    d.rectangle(b, fill=(4, 8, 6))
    d.rectangle(b, fill=(6, 12, 9))
    rnd = random.Random(11)
    # header line
    left(d, (b[0] + 14, b[1] + 12), "root@bt:~# ./Cypher --target 10.44.1.19 // NET", F(20, mono=True), (210, 236, 210))
    # dense code lines
    words = ["hack", "ip=", "port", "root", "/bin/sh", "eth0", "connect", "0x2c", "dns",
             "ssh", "auth", "grid", "sat", "cam", "inject", "trace", "node", "relay"]
    for i in range(21):
        y = b[1] + 44 + i * 15
        n = rnd.randint(2, 5)
        txt = " ".join(rnd.choice(words) for _ in range(n))
        col = (120, 220, 140) if i % 4 else (190, 245, 190)
        left(d, (b[0] + 14, y), txt, F(15, mono=True), col)
    # wireframe globe right of centre
    cx, cy, rr = b[0] + 700, b[1] + 300, 128
    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=(70, 170, 96), width=2)
    for k in range(1, 5):
        w = rr * math.cos(k * 0.31)
        d.arc([cx - w, cy - rr, cx + w, cy + rr], 0, 360, fill=(60, 150, 88), width=2)
    for k in range(1, 3):
        hh = rr * k / 3
        d.line([cx - rr * math.cos(k * 0.42), cy - hh, cx + rr * math.cos(k * 0.42), cy + hh],
               fill=(60, 150, 88), width=2)
        d.line([cx - rr * math.cos(k * 0.42), cy + hh, cx + rr * math.cos(k * 0.42), cy - hh],
               fill=(60, 150, 88), width=2)
    d.line([cx, cy - rr, cx, cy + rr], fill=(60, 150, 88), width=2)
    # gold eye / pyramid logo, top right
    ex, ey = b[0] + 900, b[1] + 96
    d.polygon([(ex, ey - 46), (ex + 40, ey + 26), (ex - 40, ey + 26)], fill=GOLD)
    d.polygon([(ex, ey - 24), (ex + 24, ey + 20), (ex - 24, ey + 20)], fill=(4, 8, 6))
    d.ellipse([ex - 12, ey + 2, ex + 12, ey + 18], fill=GOLD)
    d.line([ex - 44, ey + 30, ex + 44, ey + 30], fill=GOLD, width=4)
    # FSOCIETY wordmark across the lower screen
    left(d, (b[0] + 150, b[1] + 612), "FSOCIETY", F(96), (238, 242, 236), tracking=2)
    for i in range(6):
        left(d, (b[0] + 760, b[1] + 636 + i * 16),
             rnd.choice(["clear/CONTINUED...", "+ login v7.00", "> _ b_ _ _ _"]),
             F(14, mono=True), (120, 200, 130))
    layer, org = scan(d, b, GREEN_T, 3, 16)
    A.img.paste(Image.alpha_composite(A.img.crop(b).convert("RGBA"), layer).convert("RGB"), org)
    g.rectangle(b, fill=(0, 0, 0))
    A.glow_from(b, 0.62)
    g.text((b[0] + 14, b[1] + 12), "root@bt:~# ./Cypher", font=F(20, mono=True), fill=(120, 210, 130))
    g.polygon([(ex, ey - 46), (ex + 40, ey + 26), (ex - 40, ey + 26)], fill=(120, 96, 16))
    g.text((b[0] + 150, b[1] + 612), "FSOCIETY", font=F(96), fill=(120, 130, 120))
    g.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=(40, 110, 60), width=2)

    # ---- amber clock module ----------------------------------------------
    b = A.add("clock", (1032, 0, 1344, 232))
    d.rectangle(b, fill=(10, 8, 6))
    d.rectangle([b[0] + 6, b[1] + 6, b[2] - 6, b[3] - 6], outline=(60, 46, 20), width=2)
    left(d, (b[0] + 26, b[1] + 16), "WEDNESDAY", F(20, mono=True), AMBER_T)
    left(d, (b[0] + 18, b[1] + 44), "18:07", F(104), (255, 176, 56))
    left(d, (b[0] + 28, b[1] + 142), "16-04-2025", F(26, mono=True), (200, 120, 40))
    for i in range(11):
        h = 6 + (i * 7) % 26
        d.rectangle([b[0] + 118 + i * 16, b[1] + 190 - h, b[0] + 130 + i * 16, b[1] + 190],
                    fill=AMBER_T if i % 3 else (120, 70, 20))
    g.rectangle(b, fill=(0, 0, 0))
    A.glow_from(b, 0.75)
    g.text((b[0] + 18, b[1] + 44), "18:07", font=F(104), fill=(200, 120, 30))
    g.text((b[0] + 26, b[1] + 16), "WEDNESDAY", font=F(20, mono=True), fill=(150, 100, 30))

    # ---- green temperature readout ---------------------------------------
    b = A.add("temp", (1352, 0, 1576, 232))
    d.rectangle(b, fill=(8, 12, 9))
    d.rectangle([b[0] + 8, b[1] + 8, b[2] - 8, b[3] - 8], outline=(24, 60, 34), width=3)
    left(d, (b[0] + 14, b[1] + 56), "22\u00b0C", F(96, mono=True), GREEN_T)
    left(d, (b[0] + 18, b[1] + 168), "HC", F(30, mono=True), (60, 140, 80))
    g.rectangle(b, fill=(0, 0, 0))
    A.glow_from(b, 0.8)
    g.text((b[0] + 14, b[1] + 56), "22\u00b0C", font=F(96, mono=True), fill=(90, 210, 100))

    # ---- IBIT23 name bar -------------------------------------------------
    b = A.add("ibit", (1584, 0, 2048, 232))
    d.rectangle(b, fill=(14, 14, 15))
    left(d, (b[0] + 14, b[1] + 60), "IBIT23", F(112), (206, 202, 190), tracking=1)
    d.rectangle([b[0] + 14, b[1] + 190, b[2] - 14, b[1] + 196], fill=(120, 118, 108))
    for i in range(18):
        d.rectangle([b[0] + 16 + i * 24, b[1] + 204, b[0] + 30 + i * 24, b[1] + 222],
                    fill=(150, 148, 138) if i % 2 else (60, 58, 54))

    # ---- fold-out sysinfo screen ----------------------------------------
    b = A.add("fold", (1032, 240, 1344, 560))
    d.rectangle(b, fill=(12, 10, 12))
    d.rectangle([b[0], b[1], b[2], b[1] + 40], fill=(24, 20, 24))
    left(d, (b[0] + 10, b[1] + 8), "18:07", F(34), (232, 226, 214))
    left(d, (b[0] + 150, b[1] + 14), "SYSINFO", F(18, mono=True), (150, 140, 150))
    # charts
    for i in range(14):
        h = 8 + (i * 11) % 40
        d.rectangle([b[0] + 12 + i * 12, b[1] + 108 - h, b[0] + 20 + i * 12, b[1] + 108],
                    fill=(210, 80, 60) if i % 5 == 0 else (200, 190, 180))
    d.rectangle([b[0] + 12, b[1] + 122, b[2] - 12, b[1] + 126], fill=(90, 84, 90))
    # icon grid
    labels = ["TN", "CD", "N", "S"]
    for i, lab in enumerate(labels):
        x = b[0] + 16 + (i % 2) * 84
        y = b[1] + 146 + (i // 2) * 60
        d.rectangle([x, y, x + 68, y + 46], outline=(120, 110, 120), width=2)
        center(d, (x + 34, y + 17), lab, F(22), (230, 224, 214))
        center(d, (x + 34, y + 34), "0" + str(i + 1), F(13, mono=True), (150, 140, 150))
    d.polygon([(b[0] + 250, b[1] + 250), (b[0] + 282, b[1] + 300), (b[0] + 218, b[1] + 300)],
              fill=(220, 70, 50))
    left(d, (b[0] + 240, b[1] + 268), "!", F(28), (240, 230, 220))
    for i in range(3):
        d.rectangle([b[0] + 12, b[1] + 286 + i * 12, b[0] + 190 - i * 40, b[1] + 292 + i * 12],
                    fill=(40, 190, 190))
    g.rectangle(b, fill=(0, 0, 0))
    A.glow_from(b, 0.5)
    g.text((b[0] + 10, b[1] + 8), "18:07", font=F(34), fill=(150, 140, 120))
    g.rectangle([b[0] + 12, b[1] + 286, b[0] + 190, b[1] + 292], fill=(30, 150, 150))

    # ---- orange QR pad ---------------------------------------------------
    b = A.add("qr", (1352, 240, 1576, 464))
    d.rectangle(b, fill=(16, 16, 16))
    qr(d, b[0] + 14, b[1] + 14, 196, (250, 120, 26), (16, 16, 16), 25, seed=31)
    for xx, yy in ((b[0] + 4, b[1] + 4), (b[2] - 20, b[1] + 4), (b[0] + 4, b[3] - 20),
                   (b[2] - 20, b[3] - 20)):
        d.rectangle([xx, yy, xx + 16, yy + 16], fill=(250, 120, 26))

    # ---- hazard chevrons -------------------------------------------------
    b = A.add("haz", (1584, 240, 2048, 320))
    hazard(d, b, GOLD, (18, 16, 14), 34)

    # ---- small labels ----------------------------------------------------
    b = A.add("ports", (1584, 328, 2048, 400))
    d.rectangle(b, fill=(14, 14, 15))
    left(d, (b[0] + 8, b[1] + 6), "0xC3  USB-C 10G  HD-IO  DC 19V", F(24, mono=True), (198, 194, 184))

    b = A.add("stencil", (1584, 408, 2048, 480))
    d.rectangle(b, fill=(14, 14, 15))
    left(d, (b[0] + 8, b[1] + 4), "KIRCHNER FIELD DECK // 2140", F(22, mono=True), (150, 146, 138))

    # ---- key legends: black caps, amber glyphs ---------------------------
    b = A.add("keys", (0, 768, 1180, 1272))
    d.rectangle(b, fill=(10, 10, 11))
    rows = [("1234567890[]", 1.0), ("QWERTYUIOP;", 1.0), ("ASDFGHJKL'", 1.05),
            ("ZXCVBNM,./", 1.1)]
    y = b[1] + 8
    kh = 84
    for ri, (chars, pad) in enumerate(rows):
        n = len(chars)
        kw = (b[2] - b[0]) / (n + 0.6)
        for i, ch in enumerate(chars):
            x0 = b[0] + 8 + i * kw * pad
            d.rounded_rectangle([x0, y, x0 + kw * 0.92, y + kh], radius=10,
                                fill=(26, 26, 27), outline=(8, 8, 9), width=3)
            center(d, (x0 + kw * 0.46, y + kh * 0.52), ch, F(44, mono=True), (230, 156, 44))
        y += kh + 12
    # bottom row: modifiers + spacebar + arrows
    kw = (b[2] - b[0]) / 14.0
    labels = [("CTRL", 1.4), ("ALT", 1.2), ("", 5.2), ("FN", 1.2), ("", 1.2), ("", 1.2), ("", 1.2)]
    x0 = b[0] + 8
    for lab, mul in labels:
        w = kw * mul
        d.rounded_rectangle([x0, y, x0 + w - 6, y + kh], radius=10, fill=(26, 26, 27),
                            outline=(8, 8, 9), width=3)
        if lab:
            center(d, (x0 + w / 2 - 3, y + kh / 2), lab, F(26, mono=True), (226, 150, 40))
        x0 += w
    for k in range(3):
        x = x0 + k * 40
        d.rounded_rectangle([x, y + 26, x + 34, y + 58], radius=6, fill=(26, 26, 27),
                            outline=(8, 8, 9), width=2)
    g.rectangle(b, fill=(0, 0, 0))

    # ---- ribbed handle / spine texture -----------------------------------
    b = A.add("ribs", (1188, 768, 2048, 860))
    d.rectangle(b, fill=(18, 18, 19))
    for i in range(40):
        d.rectangle([b[0] + 6 + i * 21, b[1] + 4, b[0] + 16 + i * 21, b[3] - 4],
                    fill=(30, 30, 32))

    # ---- speaker / status LCD strip --------------------------------------
    b = A.add("lcd", (1188, 868, 2048, 940))
    d.rectangle(b, fill=(8, 20, 10))
    left(d, (b[0] + 8, b[1] + 8), "DECKD >> LINK 04  RAM 28/30", F(26, mono=True), (110, 220, 110))
    for i in range(10):
        d.rectangle([b[0] + 640 + i * 16, b[1] + 8, b[0] + 650 + i * 16, b[1] + 28],
                    fill=(40, 140, 60))
    g.rectangle(b, fill=(0, 0, 0))
    g.text((b[0] + 8, b[1] + 8), "DECKD >> LINK 04", font=F(26, mono=True), fill=(80, 180, 90))

    # ---- spare marks -----------------------------------------------------
    b = A.add("ink", (1188, 948, 2048, 1024))
    d.rectangle(b, fill=(12, 12, 13))

    b = A.add("gold", (1188, 1030, 1500, 1272))
    d.rectangle(b, fill=(14, 14, 15))
    d.polygon([(b[0] + 20, b[3] - 40), (b[0] + 140, b[1] + 40), (b[0] + 168, b[1] + 40),
               (b[0] + 48, b[3] - 40)], fill=GOLD)
    d.polygon([(b[0] + 46, b[3] - 40), (b[0] + 166, b[1] + 40), (b[0] + 182, b[1] + 40),
               (b[0] + 62, b[3] - 40)], fill=(90, 74, 20))

    b = A.add("red", (1508, 1030, 1620, 1272))
    d.rectangle(b, fill=(20, 10, 10))
    left(d, (b[0] + 8, b[1] + 30), "S", F(60), (220, 60, 50))

    A.save("nm_deck", 1.0)
    return A.rects


if __name__ == "__main__":
    character_atlas()
    deck_atlas()
    print("textures ->", OUT)
