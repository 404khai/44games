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
    """The runner's print atlas lives in nm_atlas.py (one source of truth)."""
    import nm_atlas
    return nm_atlas.character_atlas()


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
