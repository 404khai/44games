"""Decal atlases for the WARDEN enemy cast (id-officer, scout, gunner, marksman).

Run with the local venv python (Pillow): ~/.capy/work/pp1/venv/bin/python generate_enemy_textures.py
Opaque panels: each region is painted on the plate colour it sits on, so the quad needs no alpha.
"""
import os, math
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "art", "textures", "enemies")
FONTS = os.path.join(REPO, "game", "assets", "ui", "fonts")
os.makedirs(OUT, exist_ok=True)

PLATE   = (217, 220, 214)   # hull_white #D9DCD6
BONE    = (230, 232, 227)   # #E6E8E3
INK     = (10, 11, 13)      # #0A0B0D
GRAPH   = (28, 30, 33)      # #1C1E21
ORANGE  = (255, 106, 26)    # #FF6A1A
MAGENTA = (255, 30, 158)    # #FF1E9E
PINK    = (230, 67, 103)    # chip.jpeg face label
GOLD    = (255, 217, 126)   # #FFD97E
ACID    = (200, 255, 30)

ATLAS = 1024


def display(size):
    return ImageFont.truetype(os.path.join(FONTS, "SairaExtraCondensed-Bold.ttf"), size)


def mono(size, bold=True):
    f = "SpaceMono-Bold.ttf" if bold else "SpaceMono-Regular.ttf"
    return ImageFont.truetype(os.path.join(FONTS, f), size)


def ctext(d, xy, text, font, fill, tracking=0):
    if tracking:
        widths = [d.textlength(c, font=font) for c in text]
        total = sum(widths) + tracking * (len(text) - 1)
        x = xy[0] - total / 2
        asc, desc = font.getmetrics()
        for c, w in zip(text, widths):
            d.text((x, xy[1] - (asc + desc) / 2), c, font=font, fill=fill)
            x += w + tracking
        return
    bbox = d.textbbox((0, 0), text, font=font)
    d.text((xy[0] - (bbox[2] - bbox[0]) / 2 - bbox[0], xy[1] - (bbox[3] - bbox[1]) / 2 - bbox[1]),
           text, font=font, fill=fill)


def ltext(d, xy, text, font, fill, tracking=0):
    x, y = xy
    asc, desc = font.getmetrics()
    for c in text:
        d.text((x, y - (asc + desc) / 2), c, font=font, fill=fill)
        x += d.textlength(c, font=font) + tracking



def fit(font_name, text, size, maxw, lo=10):
    """Largest size <= size whose rendered width fits maxw."""
    while size > lo:
        f = display(size) if font_name == "d" else mono(size)
        w = sum(f.getlength(c) for c in text)
        if w <= maxw:
            return f
        size -= 1
    return display(lo) if font_name == "d" else mono(lo)


def lfit(d, xy, text, kind, size, maxw, fill, tracking=0):
    f = fit(kind, text, size, maxw)
    ltext(d, xy, text, f, fill, tracking)


def cfit(d, xy, text, kind, size, maxw, fill, tracking=0):
    f = fit(kind, text, size, maxw)
    ctext(d, xy, text, f, fill, tracking)


def gate(d, cx, cy, h, fill, w=None):
    """Faction mark: a square gate with a bar through it (WARDEN)."""
    w = w or h
    t = max(3, int(h * 0.14))
    x0, y0 = cx - w / 2, cy - h / 2
    d.rectangle([x0, y0, x0 + w, y0 + h], outline=fill, width=t)
    d.rectangle([cx - t / 2, y0 + h * 0.12, cx + t / 2, y0 + h * 0.88], fill=fill)
    tt = max(2, int(h * 0.08))
    d.rectangle([x0 + w * 0.18, cy - tt / 2, x0 + w * 0.34, cy + tt / 2], fill=fill)
    d.rectangle([x0 + w * 0.66, cy - tt / 2, x0 + w * 0.82, cy + tt / 2], fill=fill)


def hazard(d, box, stripe=18, fg=INK, bg=(255, 210, 31)):
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=bg)
    h = y1 - y0
    x = x0 - h
    while x < x1 + h:
        d.polygon([(x, y1), (x + stripe, y1), (x + stripe + h, y0), (x + h, y0)], fill=fg)
        x += stripe * 2


def register(d, x, y, s, col):
    d.rectangle([x - s, y, x + s, y + 2], fill=col)
    d.rectangle([x, y - s, x + 2, y + s], fill=col)


# --------------------------------------------------------------------------
def chest_panel(arch, num, code, name, accent, plate=PLATE):
    W, H = 512, 400
    img = Image.new("RGB", (W, H), plate)
    d = ImageDraw.Draw(img)
    hazard(d, (0, 0, W, 24), 14, INK, (255, 210, 31))
    cfit(d, (148, 205), num, "d", 290, 250, INK, tracking=-8)
    d.rectangle([288, 92, 300, 330], fill=accent)
    gate(d, 318, 76, 44, INK, 40)
    lfit(d, (352, 152), code, "d", 54, 152, INK, tracking=1)
    lfit(d, (352, 198), name, "d", 46, 152, accent, tracking=1)
    lfit(d, (352, 244), "WARDEN DIV." + arch, "m", 16, 152, GRAPH, tracking=0)
    lfit(d, (352, 272), "chg. " + num + " / 003", "m", 15, 152, GRAPH, tracking=0)
    lfit(d, (352, 300), "SEAL-LOCK", "m", 15, 152, GRAPH, tracking=0)
    register(d, 258, 356, 7, GRAPH)
    return img


def back_panel(arch, num, code, accent):
    W, H = 512, 400
    img = Image.new("RGB", (W, H), PLATE)
    d = ImageDraw.Draw(img)
    cfit(d, (256, 150), num, "d", 250, 300, INK, tracking=-6)
    lfit(d, (60, 296), "WARDEN // " + code, "m", 26, 380, GRAPH, tracking=1)
    d.rectangle([60, 320, 200, 326], fill=accent)
    hazard(d, (318, 340, 452, 376), 12, INK, (255, 210, 31))
    for i, y in enumerate((52, 80, 108)):
        ltext(d, (60, y), "SEAL", mono(24), GRAPH, tracking=3)
    return img


def shoulder_panel(accent, label):
    W, H = 256, 192
    img = Image.new("RGB", (W, H), PLATE)
    d = ImageDraw.Draw(img)
    gate(d, 66, 96, 100, INK, 88)
    lfit(d, (128, 76), label, "d", 46, 118, accent, tracking=1)
    lfit(d, (128, 120), "WD", "m", 30, 118, GRAPH, tracking=2)
    d.rectangle([128, 148, 244, 152], fill=accent)
    return img


def helmet_panel(num, accent):
    W, H = 256, 96
    img = Image.new("RGB", (W, H), PLATE)
    d = ImageDraw.Draw(img)
    lfit(d, (10, H * 0.5), "A" + num + " // ABD", "m", 26, 186, GRAPH, tracking=1)
    d.rectangle([206, 24, 212, 72], fill=accent)
    gate(d, 234, 48, 30, INK, 30)
    return img


def thigh_panel(num, accent, name):
    W, H = 256, 256
    img = Image.new("RGB", (W, H), PLATE)
    d = ImageDraw.Draw(img)
    lfit(d, (14, 52), "SEC " + num, "d", 62, 168, INK, tracking=1)
    lfit(d, (14, 108), "ATD://" + num + "43", "m", 20, 168, GRAPH, tracking=1)
    d.rectangle([14, 134, W - 14, 139], fill=accent)
    hazard(d, (14, 158, 160, 204), 10, INK, (255, 210, 31))
    lfit(d, (170, 168), "chg.", "m", 20, 72, GRAPH, tracking=1)
    lfit(d, (170, 192), name, "m", 15, 72, accent, tracking=1)
    return img


def belt_panel(num, accent):
    W, H = 256, 112
    img = Image.new("RGB", (W, H), GRAPH)
    d = ImageDraw.Draw(img)
    lfit(d, (12, H * 0.38), "WARDEN", "m", 26, 150, BONE, tracking=3)
    lfit(d, (12, H * 0.68), "DIV." + num + " / SEAL " + num, "m", 16, 230, accent, tracking=1)
    return img


def chip_label():
    """The ID chip face from references/chip.jpeg: pink label, CAPTAIN, +, EXP, gold contacts."""
    W, H = 256, 256
    img = Image.new("RGB", (W, H), (18, 19, 22))
    d = ImageDraw.Draw(img)
    d.polygon([(24, 20), (194, 20), (232, 54), (232, 152), (24, 152)], fill=PINK)
    for i in range(-6, 11):
        x = 10 + i * 24
        d.polygon([(x, 152), (x + 8, 152), (x + 36, 20), (x + 28, 20)], fill=(246, 128, 156))
    lab = Image.new("RGBA", (210, 96), (0, 0, 0, 0))
    ctext(ImageDraw.Draw(lab), (105, 48), "CAPTAIN", display(54), (255, 255, 255))
    lab = lab.rotate(30, resample=Image.BICUBIC, center=(105, 48))
    img.paste(lab, (12, 26), lab)
    d.rectangle([190, 40, 212, 48], fill=(255, 255, 255))
    d.rectangle([197, 33, 205, 55], fill=(255, 255, 255))
    d.rectangle([24, 152, 232, 188], fill=(16, 17, 19))
    cfit(d, (128, 170), "EXP", "d", 40, 120, (255, 255, 255), tracking=4)
    d.rectangle([28, 196, 228, 216], fill=(120, 26, 30))
    for i in range(6):
        x = 34 + i * 33
        d.rectangle([x, 192, x + 24, 228], fill=GOLD)
    d.rectangle([0, 0, W - 1, H - 1], outline=(8, 9, 11), width=6)
    return img


def clearance_panel():
    """Officer's shoulder clearance marker."""
    W, H = 256, 256
    img = Image.new("RGB", (W, H), MAGENTA)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 30], fill=(24, 8, 20))
    lfit(d, (10, 15), "AUTHORITY", "m", 20, 236, (255, 255, 255), tracking=2)
    cfit(d, (W * 0.5, H * 0.52), "CLR", "d", 118, 210, (255, 255, 255), tracking=2)
    cfit(d, (W * 0.5, H * 0.76), "00 - SECTOR LOCK", "m", 20, 226, (24, 8, 24), tracking=1)
    gate(d, W * 0.5, H * 0.9, 34, (255, 255, 255), 34)
    return img


def weapon_panel(code, name, accent, hazard_band=True):
    """Painted white munition panel with ink stencils (reads at 20 m, like the rifle reference)."""
    W, H = 512, 128
    img = Image.new("RGB", (W, H), PLATE)
    d = ImageDraw.Draw(img)
    lfit(d, (14, 38), code, "d", 66, 150, INK, tracking=2)
    lfit(d, (14, 80), name, "d", 40, 150, accent, tracking=2)
    lfit(d, (176, 38), "WARDEN ARM.", "m", 18, 190, INK, tracking=1)
    lfit(d, (176, 64), "TNSN SPEC BAND", "m", 18, 190, (70, 76, 82), tracking=1)
    lfit(d, (176, 90), "GH-C13K-ET982-550", "m", 16, 190, (70, 76, 82), tracking=1)
    d.rectangle([382, 22, 390, 106], fill=accent)
    gate(d, 424, 64, 58, INK, 54)
    if hazard_band:
        hazard(d, (452, 20, 512, 108), 8, INK, (255, 210, 31))
    d.rectangle([0, 0, W - 1, H - 1], outline=(24, 26, 29), width=3)
    return img


SHEET = {}


def pack(arch, items):
    """Pack named panels into one 1024 atlas; returns {name: (u0,v0,u1,v1)} in UV space."""
    atlas = Image.new("RGB", (ATLAS, ATLAS), PLATE)
    rects = {}
    x = y = 0
    rowh = 0
    for name, im in items:
        if x + im.width > ATLAS:
            x = 0
            y += rowh
            rowh = 0
        atlas.paste(im, (x, y))
        rects[name] = (x / ATLAS, 1 - (y + im.height) / ATLAS, (x + im.width) / ATLAS, 1 - y / ATLAS)
        x += im.width
        rowh = max(rowh, im.height)
    path = os.path.join(OUT, "enemy_%s_decal.png" % arch)
    atlas.save(path)
    SHEET[arch] = rects
    return path


ARCHS = {
    "id_officer": dict(num="00", code="WD-00", name="AUTHORITY", accent=MAGENTA, div="0"),
    "scout":      dict(num="02", code="WD-02", name="SCOUT",     accent=ORANGE,  div="2"),
    "gunner":     dict(num="05", code="WD-05", name="HEAVY",     accent=ORANGE,  div="5"),
    "marksman":   dict(num="08", code="WD-08", name="MARKS",     accent=ORANGE,  div="8"),
}

if __name__ == "__main__":
    for arch, a in ARCHS.items():
        items = [
            ("chest", chest_panel(a["div"], a["num"], a["code"], a["name"], a["accent"])),
            ("back", back_panel(a["div"], a["num"], a["code"], a["accent"])),
            ("shoulder", shoulder_panel(a["accent"], a["name"])),
            ("shoulderR", shoulder_panel(a["accent"], a["num"])),
            ("helmet", helmet_panel(a["num"], a["accent"])),
            ("thigh", thigh_panel(a["num"], a["accent"], a["name"])),
            ("belt", belt_panel(a["div"], a["accent"])),
        ]
        if arch == "id_officer":
            items.append(("chip", chip_label()))
            items.append(("clearance", clearance_panel()))
        p = pack(arch, items)
        print("wrote", p, len(items), "panels")
    # weapons
    wpn = {
        "rifle": ("WD-04", "RIFLE", ORANGE),
        "heavy": ("WD-05", "HEAVY", ORANGE),
        "marksman": ("WD-08", "MARKS", ORANGE),
    }
    for name, (code, label, acc) in wpn.items():
        atlas = weapon_panel(code, label, acc)
        atlas.save(os.path.join(OUT, "enemy_wpn_%s_decal.png" % name))
        print("wrote weapon", name)
    import json
    json.dump(SHEET, open(os.path.join(OUT, "enemy_decal_rects.json"), "w"), indent=1)
    print("rects ->", os.path.join(OUT, "enemy_decal_rects.json"))
