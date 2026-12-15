"""Draw the structure kits' world graphics as transparent PNGs.

The four structure kits (oil platform, derelict tower, facility tower, future structures) need
function labels, zone numbers, stencils and hazard bands at architecture scale, following
docs/style-guide.md section 5: flat offsets, ALL CAPS display type, mono microtext, `//` and `-`
separators, two-digit indices, hazard stripes at 45 degrees with stripe width equal to gap.

These decals are the same files the Blender kits texture onto their plates and the same files
Godot `Decal` nodes can use, so a mark is drawn once and appears identically in a Cycles still
and in engine.

    python3 art/scripts/environment/make_structure_decals.py
"""

import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "environment", "structures", "decals")
FONTS = os.path.join(ROOT, "game", "assets", "ui", "fonts")

DISPLAY = os.path.join(FONTS, "SairaExtraCondensed-Bold.ttf")
MONO = os.path.join(FONTS, "SpaceMono-Bold.ttf")

BONE = (230, 232, 227, 255)
VOID = (10, 11, 13, 255)
ACID = (200, 255, 30, 255)
HAZARD = (255, 210, 31, 255)
ORANGE = (255, 106, 26, 255)
STEEL = (142, 148, 153, 255)
RED = (255, 42, 61, 255)
CYAN = (34, 224, 214, 255)
RUST = (168, 96, 48, 255)


def font(path: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(path, size)


def canvas(w: int, h: int) -> tuple:
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def tracked(draw: ImageDraw.ImageDraw, text: str, f, x: int, y: int, fill, tracking: int) -> int:
    """Draw type with extra letter spacing; returns the end x."""
    for ch in text:
        draw.text((x, y), ch, font=f, fill=fill)
        x += draw.textlength(ch, font=f) + tracking
    return x


def width_of(text: str, f, tracking: int = 0) -> int:
    return int(sum(ImageDraw.Draw(Image.new("RGBA", (1, 1))).textlength(c, font=f) for c in text)
               + tracking * max(0, len(text) - 1))


def centred(draw: ImageDraw.ImageDraw, text: str, f, cx: int, y: int, fill, tracking: int = 0) -> None:
    tracked(draw, text, f, int(cx - width_of(text, f, tracking) / 2), y, fill, tracking)


def stripes(img: Image.Image, w: int, h: int, period: int, a, b) -> None:
    """45 degree hazard stripes, stripe width equal to gap width."""
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, h], fill=a)
    off = -h
    while off < w + h:
        d.polygon([(off, h), (off + period // 2, h), (off + period // 2 + h, 0), (off + h, 0)], fill=b)
        off += period


def barcode(draw: ImageDraw.ImageDraw, x: int, y: int, w: int, h: int, fill, seed: int = 7) -> None:
    pos = x
    n = 0
    while pos < x + w - 3:
        seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
        bar = 2 + (seed >> 13) % 5
        if n % 3:
            draw.rectangle([pos, y, pos + bar, y + h], fill=fill)
        pos += bar + 3
        n += 1


def registration(draw: ImageDraw.ImageDraw, x: int, y: int, size: int, fill) -> None:
    t = max(1, size // 8)
    draw.rectangle([x - size // 2, y - t // 2, x + size // 2, y + t // 2], fill=fill)
    draw.rectangle([x - t // 2, y - size // 2, x + t // 2, y + size // 2], fill=fill)


def save(img: Image.Image, name: str) -> None:
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, name))
    print("  %-28s %dx%d" % (name, img.width, img.height))


# --- hazard and caution bands --------------------------------------------------------------------

def hazard_band() -> None:
    img, _ = canvas(512, 128)
    stripes(img, 512, 128, 64, HAZARD, VOID)
    save(img, "decal_hazard_band.png")


def rust_hazard_band() -> None:
    img, _ = canvas(512, 128)
    stripes(img, 512, 128, 64, (26, 22, 18, 255), ORANGE)
    save(img, "decal_hazard_band_rust.png")


def caution_plate() -> None:
    img, d = canvas(1024, 256)
    stripes(Image.new("RGBA", (1, 1)), 1, 1, 2, VOID, VOID)
    d.rectangle([0, 0, 1024, 256], fill=(0, 0, 0, 0))
    stripes(img, 1024, 44, 88, HAZARD, VOID)
    d.rectangle([0, 212, 1024, 256], fill=ORANGE)
    tracked(d, "CAUTION", font(DISPLAY, 132), 28, 44, BONE, 6)
    tracked(d, "DECK EDGE // NO STEP", font(MONO, 34), 34, 166, HAZARD, 4)
    tracked(d, "OIL-02", font(MONO, 30), 862, 220, VOID, 2)
    save(img, "decal_caution_deck.png")


# --- facility: Wardens stencil, clearance, bays ---------------------------------------------------

def wardens_stencil() -> None:
    img, d = canvas(1024, 512)
    d.polygon([(150, 96), (210, 96), (180, 40)], fill=ACID)
    d.polygon([(150, 200), (210, 200), (180, 256)], fill=ACID)
    d.rectangle([176, 96, 184, 200], fill=ACID)
    tracked(d, "WARDENS", font(DISPLAY, 150), 250, 60, BONE, 8)
    tracked(d, "SECURITY // SECTOR 04", font(MONO, 34), 254, 232, ACID, 5)
    barcode(d, 254, 292, 380, 40, BONE, 11)
    tracked(d, "WD-00 / CONTRACT 44", font(MONO, 26), 254, 356, STEEL, 3)
    registration(d, 900, 120, 44, STEEL)
    registration(d, 900, 380, 44, STEEL)
    save(img, "decal_wardens_stencil.png")


def clearance_marker() -> None:
    img, d = canvas(512, 512)
    d.rectangle([0, 0, 512, 512], outline=None)
    d.rectangle([16, 16, 496, 496], outline=BONE, width=6)
    tracked(d, "CLEARANCE", font(MONO, 44), 44, 62, BONE, 8)
    d.rectangle([44, 128, 468, 132], fill=ACID)
    centred(d, "C-2", font(DISPLAY, 250), 256, 140, BONE)
    tracked(d, "HOLD", font(MONO, 40), 56, 396, ACID, 6)
    tracked(d, "ID", font(MONO, 40), 380, 396, CYAN, 6)
    for i in range(3):
        d.polygon([(220 + i * 34, 410), (240 + i * 34, 430), (220 + i * 34, 450)], fill=ACID)
    save(img, "decal_clearance_c2.png")


def clearance_denied() -> None:
    img, d = canvas(512, 512)
    d.rectangle([16, 16, 496, 496], outline=RED, width=6)
    tracked(d, "READER // DENIED", font(MONO, 34), 44, 58, RED, 4)
    centred(d, "X", font(DISPLAY, 240), 256, 150, RED)
    tracked(d, "ID REQUIRED", font(MONO, 40), 60, 400, BONE, 4)
    save(img, "decal_clearance_denied.png")


def bay_number() -> None:
    img, d = canvas(512, 512)
    centred(d, "07", font(DISPLAY, 420), 256, 40, BONE)
    tracked(d, "BAY // SERVER HALL", font(MONO, 30), 60, 452, STEEL, 3)
    save(img, "decal_bay_07.png")


def server_code() -> None:
    img, d = canvas(1024, 256)
    tracked(d, "SRV-03 // COLD AISLE", font(DISPLAY, 96), 24, 40, BONE, 4)
    tracked(d, "RACK 14 / 2.2 KW / CLEARANCE C-1", font(MONO, 26), 28, 152, STEEL, 2)
    barcode(d, 28, 196, 560, 30, BONE, 5)
    d.rectangle([700, 40, 700 + 260, 186], outline=ACID, width=4)
    tracked(d, "WARDENS", font(MONO, 34), 722, 74, ACID, 3)
    tracked(d, "MAINT.", font(MONO, 26), 722, 128, BONE, 2)
    save(img, "decal_server_code.png")


def uplink_mark() -> None:
    img, d = canvas(1024, 512)
    d.ellipse([336, 96, 688, 448], outline=ACID, width=10)
    d.ellipse([406, 166, 618, 378], outline=ACID, width=4)
    registration(d, 512, 272, 120, ACID)
    tracked(d, "UPLINK", font(DISPLAY, 150), 40, 60, BONE, 8)
    tracked(d, "// 44", font(DISPLAY, 150), 40, 200, ACID, 8)
    tracked(d, "ARRAY 02 / SKYBRIDGE", font(MONO, 28), 44, 380, BONE, 3)
    tracked(d, "SIG-LOCK OK", font(MONO, 26), 44, 424, STEEL, 3)
    save(img, "decal_uplink_mark.png")


def chevrons() -> None:
    img, d = canvas(512, 256)
    for i in range(4):
        x = 40 + i * 110
        d.polygon([(x, 24), (x + 60, 128), (x, 232), (x + 40, 232), (x + 100, 128),
                   (x + 40, 24)], fill=ACID)
    save(img, "decal_chevrons_acid.png")


def floor_number() -> None:
    img, d = canvas(512, 512)
    tracked(d, "L", font(DISPLAY, 200), 40, 60, BONE, 4)
    tracked(d, "07", font(DISPLAY, 300), 180, 20, BONE, 4)
    d.rectangle([44, 330, 468, 336], fill=STEEL)
    tracked(d, "FLOOR PLATE // 1958", font(MONO, 28), 44, 360, STEEL, 3)
    tracked(d, "CONDEMNED", font(MONO, 34), 44, 412, RED, 4)
    save(img, "decal_floor_l07.png")


def derelict_warning() -> None:
    img, d = canvas(1024, 256)
    tracked(d, "NO ENTRY", font(DISPLAY, 120), 28, 40, RED, 4)
    tracked(d, "FLOOR FAILURE // SLAB CAPACITY 0", font(MONO, 30), 34, 176, BONE, 3)
    d.rectangle([0, 0, 1024, 12], fill=RED)
    save(img, "decal_derelict_noentry.png")


def pump_label() -> None:
    img, d = canvas(1024, 256)
    tracked(d, "PUMP 02", font(DISPLAY, 116), 24, 36, BONE, 4)
    tracked(d, "VALVE CLOSED // 14 BAR", font(MONO, 30), 28, 168, HAZARD, 3)
    barcode(d, 700, 60, 280, 44, BONE, 3)
    save(img, "decal_pump_02.png")


def seal_band_rust() -> None:
    img, d = canvas(2048, 128)
    x = 0
    f = font(DISPLAY, 92)
    while x < 2048:
        x = tracked(d, "SEAL", f, x, 8, BONE, 6) + 26
        d.rectangle([x, 40, x + 10, 84], fill=ORANGE)
        x += 34
    save(img, "decal_seal_band_rust.png")


def pixel_glyph() -> None:
    img, d = canvas(256, 256)
    seed = 19
    for gy in range(8):
        for gx in range(8):
            seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
            if (seed >> 16) % 3:
                d.rectangle([16 + gx * 28, 16 + gy * 28, 16 + gx * 28 + 24, 16 + gy * 28 + 24],
                            fill=BONE if (seed >> 20) % 2 else ACID)
    save(img, "decal_pixel_glyph.png")


def main() -> None:
    print("structure decals -> " + OUT)
    hazard_band()
    rust_hazard_band()
    caution_plate()
    wardens_stencil()
    clearance_marker()
    clearance_denied()
    bay_number()
    server_code()
    uplink_mark()
    chevrons()
    floor_number()
    derelict_warning()
    pump_label()
    seal_band_rust()
    pixel_glyph()


if __name__ == "__main__":
    main()
