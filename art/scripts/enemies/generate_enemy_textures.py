"""Decal atlases for the WARDEN enemy cast.

Dark faction armour with big bone stencils, orange hazard blocks and chevrons:
graphic composition at 20 m, stencilled detail at 1 m. Opaque panels — the quad's
background is the armour colour it sits on, so no alpha is needed.
"""
import os, json
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "art", "textures", "enemies")
FONTS = os.path.join(REPO, "game", "assets", "ui", "fonts")
os.makedirs(OUT, exist_ok=True)

SLATE   = (44, 50, 56)      # EN_Plate_Slate, the faction armour
GRAPH   = (28, 30, 33)
BONE    = (232, 234, 229)
WHITE   = (255, 255, 255)
INK     = (10, 11, 13)
ORANGE  = (255, 106, 26)
HAZARD  = (255, 210, 31)
MAGENTA = (255, 30, 158)
PINK    = (230, 67, 103)
GOLD    = (255, 217, 126)
STEEL   = (142, 148, 153)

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


def fit(kind, text, size, maxw, lo=10):
    while size > lo:
        f = display(size) if kind == "d" else mono(size)
        if sum(f.getlength(c) for c in text) <= maxw:
            return f
        size -= 1
    return display(lo) if kind == "d" else mono(lo)


def lfit(d, xy, text, kind, size, maxw, fill, tracking=0):
    ltext(d, xy, text, fit(kind, text, size, maxw), fill, tracking)


def cfit(d, xy, text, kind, size, maxw, fill, tracking=0):
    ctext(d, xy, text, fit(kind, text, size, maxw), fill, tracking)


def gate(d, cx, cy, h, fill, w=None):
    """Faction mark: a heavy gate — two posts and a crossbar with tick ends."""
    w = w or h
    t = max(4, int(h * 0.22))
    x0, y0 = cx - w / 2, cy - h / 2
    d.rectangle([x0, y0, x0 + t, y0 + h], fill=fill)
    d.rectangle([x0 + w - t, y0, x0 + w, y0 + h], fill=fill)
    d.rectangle([x0, y0 + h * 0.40, x0 + w, y0 + h * 0.40 + t], fill=fill)
    d.rectangle([cx - t / 2, y0 - h * 0.10, cx + t / 2, y0], fill=fill)


def hazard(d, box, stripe=18, fg=INK, bg=HAZARD):
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=bg)
    h = y1 - y0
    x = x0 - h
    while x < x1 + h:
        d.polygon([(x, y1), (x + stripe, y1), (x + stripe + h, y0), (x + h, y0)], fill=fg)
        x += stripe * 2


def chevrons(d, box, fill, n=4, thick=0.16):
    """Bold >>> hazard chevrons, the unit's movement mark."""
    x0, y0, x1, y1 = box
    h = y1 - y0
    w = (x1 - x0) / n
    for i in range(n):
        bx = x0 + i * w
        d.polygon([(bx, y0), (bx + w * thick, y0), (bx + w * 0.78, y0 + h),
                   (bx + w * (0.78 - thick), y0 + h)], fill=fill)


def register(d, x, y, s, col):
    d.rectangle([x - s, y, x + s, y + 2], fill=col)
    d.rectangle([x, y - s, x + 2, y + s], fill=col)


# --------------------------------------------------------------------------
def chest_panel(arch, num, code, name, accent, plate=SLATE):
    W, H = 512, 400
    img = Image.new("RGB", (W, H), plate)
    d = ImageDraw.Draw(img)
    hazard(d, (0, 0, W, 22), 13, INK, HAZARD)
    # giant bay number, bone on slate
    cfit(d, (136, 172), num, "d", 300, 238, BONE, tracking=-10)
    chevrons(d, (18, 318, 150, 372), accent, 3, 0.30)
    # tight stencil column
    d.rectangle([306, 34, 316, 372], fill=accent)
    lfit(d, (330, 70), code, "d", 66, 168, BONE, tracking=1)
    lfit(d, (330, 118), name, "d", 54, 168, accent, tracking=1)
    lfit(d, (330, 160), "WARDEN DIV." + arch, "m", 17, 168, STEEL, tracking=0)
    lfit(d, (330, 184), "chg. " + num + " / 003", "m", 17, 168, STEEL, tracking=0)
    lfit(d, (330, 208), "SEAL-LOCK", "m", 17, 168, STEEL, tracking=0)
    gate(d, 244, 322, 62, BONE, 58)
    register(d, 262, 366, 8, STEEL)
    return img


def back_panel(arch, num, code, accent):
    W, H = 512, 400
    img = Image.new("RGB", (W, H), SLATE)
    d = ImageDraw.Draw(img)
    cfit(d, (250, 150), num, "d", 300, 320, BONE, tracking=-10)
    hazard(d, (40, 286, 470, 316), 16, INK, HAZARD)
    lfit(d, (42, 348), "WARDEN // " + code, "m", 30, 300, BONE, tracking=1)
    d.rectangle([348, 336, 470, 344], fill=accent)
    chevrons(d, (350, 352, 470, 392), accent, 3, 0.28)
    for y in (52, 82, 112):
        ltext(d, (42, y), "SEAL", mono(26), STEEL, tracking=4)
    return img


def shoulder_panel(accent, label):
    W, H = 256, 192
    img = Image.new("RGB", (W, H), accent)
    d = ImageDraw.Draw(img)
    gate(d, 62, 96, 116, INK, 104)
    lfit(d, (124, 70), label, "d", 54, 122, INK, tracking=1)
    lfit(d, (124, 118), "WD", "m", 34, 122, INK, tracking=2)
    d.rectangle([124, 148, 250, 158], fill=INK)
    return img


def helmet_panel(num, accent):
    W, H = 256, 96
    img = Image.new("RGB", (W, H), SLATE)
    d = ImageDraw.Draw(img)
    lfit(d, (10, H * 0.5), "A" + num + " // ABD", "m", 28, 180, BONE, tracking=1)
    d.rectangle([198, 16, 210, 80], fill=accent)
    gate(d, 232, 48, 34, BONE, 32)
    return img


def thigh_panel(num, accent, name):
    W, H = 256, 256
    img = Image.new("RGB", (W, H), SLATE)
    d = ImageDraw.Draw(img)
    lfit(d, (14, 54), "SEC " + num, "d", 74, 172, BONE, tracking=1)
    hazard(d, (14, 108, W - 14, 132), 10, INK, HAZARD)
    lfit(d, (14, 158), "ATD://" + num + "43", "m", 22, 172, STEEL, tracking=1)
    chevrons(d, (14, 186, 132, 232), accent, 3, 0.30)
    lfit(d, (146, 196), "chg.", "m", 22, 96, BONE, tracking=1)
    lfit(d, (146, 220), name, "m", 16, 96, accent, tracking=1)
    return img


def belt_panel(num, accent):
    W, H = 256, 112
    img = Image.new("RGB", (W, H), SLATE)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 18], fill=accent)
    lfit(d, (12, H * 0.44), "WARDEN", "m", 28, 140, BONE, tracking=3)
    lfit(d, (12, H * 0.78), "DIV." + num + " / SEAL " + num, "m", 18, 230, BONE, tracking=1)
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
    """Stencilled sheet-metal panel: bone copy on slate, orange block, hazard edge."""
    W, H = 512, 128
    img = Image.new("RGB", (W, H), SLATE)
    d = ImageDraw.Draw(img)
    lfit(d, (12, 40), code, "d", 74, 150, BONE, tracking=2)
    lfit(d, (12, 84), name, "d", 44, 150, accent, tracking=2)
    lfit(d, (176, 36), "WARDEN ARM.", "m", 19, 190, BONE, tracking=1)
    lfit(d, (176, 62), "TNSN SPEC BAND", "m", 19, 190, STEEL, tracking=1)
    lfit(d, (176, 88), "GH-C13K-ET982-550", "m", 17, 190, STEEL, tracking=1)
    d.rectangle([380, 18, 392, 110], fill=accent)
    gate(d, 424, 64, 62, BONE, 58)
    if hazard_band:
        hazard(d, (452, 16, 512, 112), 8, INK, HAZARD)
    d.rectangle([0, 0, W - 1, H - 1], outline=(20, 22, 25), width=3)
    return img


SHEET = {}


def pack(arch, items):
    atlas = Image.new("RGB", (ATLAS, ATLAS), SLATE)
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
        print("wrote", pack(arch, items), len(items), "panels")
    for name, (code, label, acc) in {"rifle": ("WD-04", "RIFLE", ORANGE),
                                     "heavy": ("WD-05", "HEAVY", ORANGE),
                                     "marksman": ("WD-08", "MARKS", ORANGE)}.items():
        weapon_panel(code, label, acc).save(os.path.join(OUT, "enemy_wpn_%s_decal.png" % name))
        print("wrote weapon", name)
    json.dump(SHEET, open(os.path.join(OUT, "enemy_decal_rects.json"), "w"), indent=1)
