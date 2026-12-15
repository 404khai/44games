import os
import math
from PIL import Image, ImageDraw, ImageFont
import numpy as np

GRAFT_DIR = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/sentinel-v2"
OUT_DIR = os.path.join(GRAFT_DIR, "art/textures/sentinel")
os.makedirs(OUT_DIR, exist_ok=True)

COBALT      = (199, 203, 108)   # placeholder, overwritten below
COBALT      = (10, 18, 210)
DEEP_COBALT = (7, 12, 150)
DARK_NAVY   = (9, 20, 62)
CHARCOAL    = (13, 17, 23)
INK         = (5, 6, 9)
PALE_YELLOW = (208, 220, 114)
WHITE       = (228, 233, 240)
SILVER      = (196, 204, 214)
HEEL_GREY   = (156, 166, 178)
GLOVE_GREY  = (92, 102, 112)
POUCH_GREY  = (168, 176, 186)

def get_font(size, bold=True, mono=False):
    cands = [("/System/Library/Fonts/Menlo.ttc", 1 if bold else 0),
             ("/System/Library/Fonts/Courier.ttc", 1 if bold else 0)] if mono else \
            [("/System/Library/Fonts/HelveticaNeue.ttc", 1 if bold else 0),
             ("/System/Library/Fonts/Helvetica.ttc", 1 if bold else 0),
             ("/System/Library/Fonts/Avenir Next.ttc", 0)]
    for path, idx in cands:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size, index=idx)
            except Exception:
                try:
                    return ImageFont.truetype(path, size)
                except Exception:
                    pass
    return ImageFont.load_default()

def ctext(d, xy, text, font, fill):
    bbox = d.textbbox((0, 0), text, font=font)
    tw, th = bbox[2]-bbox[0], bbox[3]-bbox[1]
    d.text((xy[0]-tw/2-bbox[0], xy[1]-th/2-bbox[1]), text, font=font, fill=fill)

def save_with_rough(img, name, ink_mask, base_rough=150, ink_rough=205):
    """Save albedo + a roughness map (ink areas rougher so black stays black under gloss)."""
    img.convert("RGB").save(os.path.join(OUT_DIR, name + ".png"))
    r = np.full((img.height, img.width), base_rough, dtype=np.uint8)
    if ink_mask is not None:
        r[ink_mask] = ink_rough
    Image.fromarray(r).save(os.path.join(OUT_DIR, name + "_rough.png"))

# ---------------------------------------------------------------------------
# CAPE: huge solid black UESC down each side, chunky black back glyph
# ---------------------------------------------------------------------------
def cape_panel(side, s_sign):
    W = H = 2048
    img = Image.new("RGB", (W, H), COBALT)
    d = ImageDraw.Draw(img)
    ink = Image.new("L", (W, H), 0)
    di = ImageDraw.Draw(ink)

    def ink_text(box_c, letter, font, stretch=(1.0, 1.0)):
        tmp = Image.new("L", (900, 760), 0)
        ctext(ImageDraw.Draw(tmp), (450, 380), letter, font, 255)
        tmp = tmp.resize((int(900*stretch[0]), int(760*stretch[1])), Image.LANCZOS)
        ink.paste(tmp, (int(box_c[0]-tmp.width/2), int(box_c[1]-tmp.height/2)), tmp)

    def ink_rect(box):
        di.rectangle(box, fill=255)

    def ink_poly(pts):
        di.polygon(pts, fill=255)

    # Huge stacked U E S C, black, solid, spanning nearly the whole panel height.
    big = get_font(620, bold=True)
    ys = [0.155, 0.395, 0.635, 0.875]
    for ch, yf in zip("UESC", ys):
        ink_text((W*0.60, H*yf), ch, big, (1.70, 1.02))
    # second, huge UESC column down the FRONT edge of the cape (visible from the front view)
    for ch, yf in zip("UESC", ys):
        ink_text((W*0.945, H*yf), ch, get_font(560, bold=True), (1.55, 0.92))

    # Back glyph: chunky mirrored double-hook "psi" on the spine side
    cx, cy = W*0.150, H*0.575
    gw, gh = W*0.235, H*0.235
    t = int(gw*0.26)
    ink_rect([cx-t//2, cy-gh*0.42, cx+t//2, cy+gh*0.55])                 # spine
    ink_rect([cx-gw*0.46, cy-gh*0.42, cx-gw*0.46+t, cy+gh*0.10])         # outer arm
    ink_rect([cx+gw*0.46-t, cy-gh*0.42, cx+gw*0.46, cy+gh*0.10])         # inner arm
    ink_rect([cx-gw*0.46, cy+gh*0.02, cx+gw*0.46, cy+gh*0.22])           # bridge
    ink_rect([cx-gw*0.38, cy+gh*0.36, cx+gw*0.38, cy+gh*0.54])           # base bar
    ink_rect([cx-gw*0.34, cy-gh*0.56, cx-gw*0.34+int(gw*0.18), cy-gh*0.36])
    ink_rect([cx+gw*0.16, cy-gh*0.56, cx+gw*0.34, cy-gh*0.36])

    arr = np.array(ink)
    img.paste(Image.new("RGB", (W, H), INK), (0, 0), Image.fromarray(arr))

    # White 丰 glyph near the hem + yellow square badges + tick dashes
    d = ImageDraw.Draw(img)
    def feng(cx, cy, w, h, color):
        bh = int(h*0.17); sw = int(w*0.20)
        d.rectangle([cx-sw//2, cy-h//2, cx+sw//2, cy+h//2], fill=color)
        for by, bw in [(cy-int(h*0.27), int(w*0.90)), (cy-int(h*0.01), int(w*0.72)), (cy+int(h*0.25), int(w*1.0))]:
            d.rectangle([cx-bw//2, by-bh//2, cx+bw//2, by+bh//2], fill=color)
    def badge(cx, cy, size_v, ax=1.6):
        hv = size_v//2; hu = int(hv*ax)
        d.rectangle([cx-hu, cy-hv, cx+hu, cy+hv], fill=PALE_YELLOW, outline=INK, width=max(3, size_v//26))
        rv = int(size_v*0.34)
        d.ellipse([cx-int(rv*ax), cy-rv, cx+int(rv*ax), cy+rv], outline=INK, width=max(4, size_v//22))

    feng(int(W*0.20), int(H*0.845), 430, 300, WHITE)
    badge(int(W*0.30), int(H*0.25), 120); badge(int(W*0.28), int(H*0.62), 120)
    badge(int(W*0.74), int(H*0.135), 128)
    f = get_font(58, bold=True, mono=True)
    t0158 = Image.new("RGBA", (300, 96), (0, 0, 0, 0))
    ctext(ImageDraw.Draw(t0158), (150, 48), "0158", f, WHITE+(255,))
    t0158 = t0158.resize((int(300*1.5), 96), Image.LANCZOS)
    img.paste(t0158, (int(W*0.74-t0158.width/2), int(H*0.195)), t0158)
    d.rectangle([int(W*0.30), int(H*0.905), int(W*0.47), int(H*0.965)], fill=PALE_YELLOW)
    # front-edge hem furniture: white glyph + yellow square cluster (reference front view)
    feng(int(W*0.845), int(H*0.80), 300, 220, WHITE)
    badge(int(W*0.80), int(H*0.62), 104)
    d.rectangle([int(W*0.90), int(H*0.90), int(W*0.985), int(H*0.955)], fill=PALE_YELLOW)
    for dy in (0.75, 0.80, 0.85, 0.90, 0.95):
        d.rectangle([int(W*0.435), int(H*dy), int(W*0.465), int(H*(dy+0.025))], fill=WHITE)

    # tick dashes/white bits are not "ink" for roughness, keep mask as letters+glyph
    if side == "L":
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
        ink = ink.transpose(Image.FLIP_LEFT_RIGHT)
    return img, np.array(ink) > 100

# ---------------------------------------------------------------------------
# HELMET
# ---------------------------------------------------------------------------
def helmet():
    W, H = 2048, 1024
    img = Image.new("RGB", (W, H), DARK_NAVY)
    d = ImageDraw.Draw(img)
    crown = int(H*0.42)
    d.rectangle([0, 0, W, crown], fill=SILVER)
    # vertical black / cobalt stripe banding over the dome (reference helmet)
    for xf, wf, col in ((0.055, 0.020, CHARCOAL), (0.125, 0.016, COBALT), (0.175, 0.012, CHARCOAL),
                        (0.235, 0.014, COBALT), (0.302, 0.010, CHARCOAL), (0.360, 0.018, COBALT),
                        (0.640, 0.018, COBALT), (0.698, 0.010, CHARCOAL), (0.765, 0.014, COBALT),
                        (0.825, 0.012, CHARCOAL), (0.875, 0.016, COBALT), (0.945, 0.020, CHARCOAL)):
        d.rectangle([int(W*xf), 0, int(W*(xf+wf)), crown], fill=col)
    d.line([(0, crown), (W, crown)], fill=CHARCOAL, width=6)
    d.polygon([(int(W*0.15), crown), (int(W*0.23), int(H*0.30)),
               (int(W*0.77), int(H*0.30)), (int(W*0.85), crown),
               (int(W*0.85), H), (int(W*0.15), H)], fill=DARK_NAVY)
    sw = int(W*0.085)
    d.rectangle([W//2-sw//2, 0, W//2+sw//2, int(H*0.86)], fill=CHARCOAL)
    d.rectangle([0, 0, sw//2, int(H*0.34)], fill=CHARCOAL)
    d.rectangle([W-sw//2, 0, W, int(H*0.34)], fill=CHARCOAL)
    d.rectangle([W//2-11, 0, W//2+11, int(H*0.10)], fill=COBALT)
    ctext(d, (W//2, int(H*0.155)), "A", get_font(84, bold=True), WHITE)
    ctext(d, (W//2, int(H*0.265)), "B", get_font(84, bold=True), WHITE)
    ctext(d, (W//2, int(H*0.375)), "D", get_font(84, bold=True), WHITE)
    ctext(d, (int(W*0.26), int(H*0.45)), "K", get_font(140, bold=True), WHITE)
    ctext(d, (int(W*0.745), int(H*0.40)), "UESC", get_font(64, bold=True), WHITE)
    for i, t in enumerate(["R 255", "G 255", "B 255"]):
        d.text((int(W*0.145), int(H*(0.24+i*0.036))), t, font=get_font(22, bold=True, mono=True), fill=(78, 86, 96))
    d.rectangle([0, int(H*0.42), int(W*0.15), int(H*0.55)], fill=CHARCOAL)
    d.rectangle([int(W*0.85), int(H*0.42), W, int(H*0.55)], fill=CHARCOAL)
    return img, None

# ---------------------------------------------------------------------------
# BACKPACK ATLAS (2x2)
# ---------------------------------------------------------------------------
def backpack():
    W = H = 2048
    img = Image.new("RGB", (W, H), PALE_YELLOW)
    d = ImageDraw.Draw(img)
    for sx in (90, 210, 760, 880):
        d.rectangle([sx, 0, sx+55, 108], fill=INK)
    f = get_font(58, bold=True)
    d.text((36, 120), "C-1", font=f, fill=INK)
    d.text((858, 120), "C-1", font=f, fill=INK)
    d.rectangle([232, 118, 446, 214], fill=INK)
    d.rectangle([578, 118, 792, 214], fill=INK)
    d.rectangle([378, 118, 646, 520], fill=INK)
    d.rectangle([232, 214, 378, 436], fill=PALE_YELLOW)
    d.rectangle([646, 214, 792, 436], fill=PALE_YELLOW)
    d.rectangle([232, 436, 446, 520], fill=INK)
    d.rectangle([578, 436, 792, 520], fill=INK)
    d.line([(0, 340), (1024, 340)], fill=CHARCOAL, width=8)
    d.line([(0, 566), (1024, 566)], fill=CHARCOAL, width=8)
    d.text((30, 490), "chg.", font=f, fill=INK)
    d.text((830, 490), "Div.", font=f, fill=INK)
    haz = Image.new("RGB", (512, 452), PALE_YELLOW)
    dh = ImageDraw.Draw(haz)
    for off in range(-600, 900, 96):
        dh.polygon([(off, 0), (off+48, 0), (off+278, 227), (off+48, 452), (off, 452), (off+230, 227)], fill=INK)
    img.paste(haz, (0, 572))
    img.paste(haz.transpose(Image.FLIP_LEFT_RIGHT), (512, 572))
    d.rectangle([0, 964, 1024, 1024], fill=INK)
    qx, qy = 1024, 0
    d.rectangle([qx, qy, qx+1024, qy+1024], fill=PALE_YELLOW, outline=CHARCOAL, width=16)
    d.line([(qx+512, qy+95), (qx+512, qy+929)], fill=INK, width=20)
    d.line([(qx+95, qy+512), (qx+929, qy+512)], fill=INK, width=20)
    fw = get_font(230, bold=True)
    ctext(d, (qx+256, qy+256), "U", fw, INK); ctext(d, (qx+768, qy+256), "E", fw, INK)
    ctext(d, (qx+256, qy+768), "S", fw, INK); ctext(d, (qx+768, qy+768), "C", fw, INK)
    qx, qy = 0, 1024
    d.rectangle([qx, qy, qx+1024, qy+1024], fill=PALE_YELLOW)
    d.rounded_rectangle([qx+140, qy+130, qx+560, qy+390], radius=45, fill=(96, 108, 86), outline=CHARCOAL, width=10)
    d.rectangle([qx+60, qy+530, qx+964, qy+632], fill=INK)
    d.rectangle([qx+60, qy+734, qx+964, qy+836], fill=INK)
    d.rectangle([qx, qy+940, qx+1024, qy+1024], fill=INK)
    qx, qy = 1024, 1024
    d.rectangle([qx, qy, qx+1024, qy+1024], fill=PALE_YELLOW)
    ctext(d, (qx+512, qy+340), "257", get_font(260, bold=True), INK)
    d.rectangle([qx+140, qy+620, qx+884, qy+698], fill=INK)
    d.rectangle([qx+140, qy+758, qx+884, qy+836], fill=INK)
    return img, None

# ---------------------------------------------------------------------------
# TORSO ATLAS (4x4) — chest/abdomen plates that wrap into the cuirass
# ---------------------------------------------------------------------------
def torso():
    W = H = 2048
    T = 512
    img = Image.new("RGB", (W, H), COBALT)
    d = ImageDraw.Draw(img)
    def tb(c, r): return (c*T, r*T, (c+1)*T, (r+1)*T)

    x0, y0, x1, y1 = tb(0, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    ctext(d, (x0+256, y0+46), "2R2", get_font(50, bold=True), DARK_NAVY)
    # stylised Marathon chest glyph (spine + two hooks + top dots + bottom bar), ~55% of the tile
    gx, gy = x0+256, y0+282
    t = 26
    d.rectangle([gx-t//2, gy-96, gx+t//2, gy+112], fill=WHITE)
    d.rectangle([gx-118, gy-96, gx-118+t, gy+20], fill=WHITE)
    d.rectangle([gx+92, gy-96, gx+118, gy+20], fill=WHITE)
    d.rectangle([gx-118, gy-20, gx+118, gy+18], fill=WHITE)
    d.rectangle([gx-72, gy+18, gx+72, gy+112], fill=WHITE)
    d.rectangle([gx-96, gy-124, gx-44, gy-100], fill=WHITE)
    d.rectangle([gx+44, gy-124, gx+96, gy-100], fill=WHITE)

    x0, y0, x1, y1 = tb(1, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.line([(x0+90, y0+256), (x0+210, y0+256)], fill=WHITE, width=8)
    d.line([(x0+150, y0+196), (x0+150, y0+316)], fill=WHITE, width=8)
    tmp = Image.new("RGBA", (420, 150), (0,0,0,0))
    ctext(ImageDraw.Draw(tmp), (210, 75), "257", get_font(124, bold=True), INK+(255,))
    img.paste(tmp.rotate(90, expand=True), (x0+340, y0+80), tmp.rotate(90, expand=True))

    x0, y0, x1, y1 = tb(2, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0+60, y0+210, x0+200, y0+350], outline=INK, width=18)
    d.rectangle([x0+105, y0+255, x0+155, y0+305], fill=INK)
    d.line([(x0+290, y0+256), (x0+410, y0+256)], fill=WHITE, width=8)
    d.line([(x0+350, y0+196), (x0+350, y0+316)], fill=WHITE, width=8)

    x0, y0, x1, y1 = tb(3, 0)
    d.rectangle([x0, y0, x1, y1], fill=DEEP_COBALT)
    d.rectangle([x0+120, y0+70, x0+392, y0+150], fill=SILVER)
    d.rectangle([x0+230, y0+70, x0+282, y0+430], fill=SILVER)
    d.rectangle([x0+120, y0+330, x0+392, y0+400], fill=SILVER)

    x0, y0, x1, y1 = tb(0, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    ctext(d, (x0+180, y0+256), "R", get_font(330, bold=True), SILVER)
    d.rectangle([x0+330, y0+238, x0+506, y0+274], fill=SILVER)

    x0, y0, x1, y1 = tb(1, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0+6, y0+238, x0+182, y0+274], fill=SILVER)
    ctext(d, (x0+330, y0+256), "S", get_font(330, bold=True), SILVER)

    x0, y0, x1, y1 = tb(2, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0+90, y0+130, x0+330, y0+382], outline=INK, width=20)
    d.rectangle([x0+150, y0+190, x0+270, y0+322], fill=INK)
    for r in range(4):
        for c in range(4):
            if (r+c) % 2 == 0:
                d.rectangle([x0+372+c*32, y0+96+r*62, x0+400+c*32, y0+152+r*62], fill=WHITE)

    x0, y0, x1, y1 = tb(3, 1)
    d.rectangle([x0, y0, x1, y1], fill=DEEP_COBALT)
    ctext(d, (x0+256, y0+256), "UESC", get_font(120, bold=True), WHITE)

    x0, y0, x1, y1 = tb(0, 2)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0+240, y0+34, x0+270, y0+206], fill=SILVER)
    ctext(d, (x0+256, y0+330), "D", get_font(150, bold=True), SILVER)

    x0, y0, x1, y1 = tb(1, 2)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    ctext(d, (x0+256, y0+256), "MT. ->", get_font(116, bold=True), SILVER)

    x0, y0, x1, y1 = tb(2, 2)
    d.rectangle([x0, y0, x1, y1], fill=DEEP_COBALT)
    tmp = Image.new("RGBA", (512, 512), (0,0,0,0))
    ctext(ImageDraw.Draw(tmp), (256, 256), "UESC", get_font(104, bold=True), SILVER+(255,))
    img.paste(tmp.rotate(24, expand=False), (x0, y0), tmp.rotate(24, expand=False))

    x0, y0, x1, y1 = tb(3, 2)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.line([(x0+120, y0+256), (x0+420, y0+256)], fill=WHITE, width=10)
    d.line([(x0+270, y0+110), (x0+270, y0+400)], fill=WHITE, width=10)

    x0, y0, x1, y1 = tb(0, 3)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    ctext(d, (x0+256, y0+300), "A", get_font(118, bold=True), SILVER)

    # (1,3) shoulder-armour pixel glyph: 5x5 checker with a bold glyph core
    x0, y0, x1, y1 = tb(1, 3)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    cs = 74
    px0 = x0 + (T - 5*cs)//2
    py0 = y0 + (T - 5*cs)//2
    pat = [[0,1,1,1,0],[1,0,1,0,1],[1,1,0,1,1],[1,0,1,0,1],[0,1,1,1,0]]
    for r_, row_ in enumerate(pat):
        for c_, bit in enumerate(row_):
            if bit:
                d.rectangle([px0+c_*cs, py0+r_*cs, px0+(c_+1)*cs, py0+(r_+1)*cs], fill=SILVER)
    d.rectangle(tb(2, 3), fill=DARK_NAVY)
    d.rectangle(tb(3, 3), fill=CHARCOAL)
    return img, None

# ---------------------------------------------------------------------------
# LIMBS & BOOTS ATLAS (4x4)
# ---------------------------------------------------------------------------
def limbs():
    W = H = 2048
    T = 512
    img = Image.new("RGB", (W, H), DARK_NAVY)
    d = ImageDraw.Draw(img)
    def tb(c, r): return (c*T, r*T, (c+1)*T, (r+1)*T)

    x0, y0, x1, y1 = tb(0, 0)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    tmp = Image.new("RGBA", (420, 120), (0,0,0,0))
    ctext(ImageDraw.Draw(tmp), (210, 60), "C-3419 //", get_font(40, bold=True, mono=True), SILVER+(255,))
    img.paste(tmp.rotate(90, expand=True), (x0+190, y0+54), tmp.rotate(90, expand=True))

    x0, y0, x1, y1 = tb(1, 0)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    d.line([(x0+126, y0+256), (x0+386, y0+256)], fill=SILVER, width=9)
    d.line([(x0+256, y0+126), (x0+256, y0+386)], fill=SILVER, width=9)

    x0, y0, x1, y1 = tb(2, 0)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    ctext(d, (x0+256, y0+230), "N1", get_font(132, bold=True), SILVER)
    d.ellipse([x0+214, y0+340, x0+298, y0+424], outline=SILVER, width=9)

    x0, y0, x1, y1 = tb(3, 0)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    ctext(d, (x0+256, y0+230), "N2", get_font(132, bold=True), SILVER)
    d.ellipse([x0+214, y0+340, x0+298, y0+424], outline=SILVER, width=9)

    x0, y0, x1, y1 = tb(0, 1)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    tmp = Image.new("RGBA", (512, 512), (0,0,0,0))
    ctext(ImageDraw.Draw(tmp), (256, 256), "UESC", get_font(140, bold=True), SILVER+(255,))
    img.paste(tmp.rotate(-68, expand=False), (x0, y0), tmp.rotate(-68, expand=False))

    x0, y0, x1, y1 = tb(1, 1)
    d.rectangle([x0, y0, x1, y1], fill=GLOVE_GREY)
    ctext(d, (x0+256, y0+260), "6", get_font(350, bold=True), WHITE)

    x0, y0, x1, y1 = tb(2, 1)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    ctext(d, (x0+256, y0+256), "<-  <-  <-", get_font(64, bold=True, mono=True), SILVER)

    x0, y0, x1, y1 = tb(3, 1)
    d.rectangle([x0, y0, x1, y1], fill=POUCH_GREY)
    ctext(d, (x0+256, y0+96), "UE", get_font(136, bold=True), CHARCOAL)
    ctext(d, (x0+256, y0+214), "SC", get_font(136, bold=True), CHARCOAL)
    acx, acy, ar = x0+256, y0+372, 92
    for i in range(4):
        a = i*math.pi/4
        d.line([(acx-int(ar*math.cos(a)), acy-int(ar*math.sin(a))),
                (acx+int(ar*math.cos(a)), acy+int(ar*math.sin(a)))], fill=INK, width=24)

    x0, y0, x1, y1 = tb(0, 2)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0, y0+206, x1, y0+306], fill=DARK_NAVY)
    d.rectangle([x0+130, y0+40, x0+382, y0+110], fill=INK)
    d.rectangle([x0+230, y0+40, x0+282, y0+206], fill=INK)
    d.rectangle([x0+150, y0+206, x0+210, y0+330], fill=INK)
    d.rectangle([x0+296, y0+206, x0+356, y0+300], fill=INK)
    d.rectangle([x0+160, y0+330, x0+352, y0+420], fill=INK)

    x0, y0, x1, y1 = tb(1, 2)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    d.rectangle([x0+130, y0+26, x0+382, y0+96], fill=SILVER)
    d.rectangle([x0+230, y0+26, x0+282, y0+150], fill=SILVER)
    tmp = Image.new("RGBA", (330, 120), (0,0,0,0))
    ctext(ImageDraw.Draw(tmp), (165, 60), "ATD://443", get_font(56, bold=True, mono=True), SILVER+(255,))
    img.paste(tmp.rotate(-90, expand=True), (x0+196, y0+172), tmp.rotate(-90, expand=True))

    x0, y0, x1, y1 = tb(2, 2)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    ctext(d, (x0+256, y0+256), "N3", get_font(176, bold=True), SILVER)

    x0, y0, x1, y1 = tb(3, 2)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    ctext(d, (x0+256, y0+256), "N4", get_font(176, bold=True), SILVER)

    # (0,3) Left shin: huge bold light-grey DG numerals spanning the whole shin
    x0, y0, x1, y1 = tb(0, 3)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    tmp = Image.new("L", (700, 380), 0)
    ctext(ImageDraw.Draw(tmp), (350, 190), "DG", get_font(330, bold=True), 255)
    m = tmp.rotate(90, expand=True).resize((340, 486))
    st = Image.new("RGB", (340, 486), DARK_NAVY)
    st.paste(Image.new("RGB", (340, 486), (178, 188, 200)), (0, 0), m)
    img.paste(st, (x0 + 86, y0 + 13))

    # (1,3) Boot instep pixel arch
    x0, y0, x1, y1 = tb(1, 3)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    ps = 76
    gx = x0+256-int(ps*1.5); gy = y0+200
    for (cx, cy) in [(1,0), (0,1), (2,1), (0,2), (2,2)]:
        d.rectangle([gx+cx*ps, gy+cy*ps, gx+(cx+1)*ps, gy+(cy+1)*ps], fill=SILVER)
    d.rectangle([gx+ps+10, gy+2*ps+8, gx+2*ps-10, gy+3*ps], fill=PALE_YELLOW)

    # (2,3) Heel back: pixel checker + ribs
    x0, y0, x1, y1 = tb(2, 3)
    d.rectangle([x0, y0, x1, y1], fill=HEEL_GREY)
    cs = 66; px0 = x0+(T-6*cs)//2; py0 = y0+40
    pat = [[0,1,1,1,1,0],[0,0,1,1,0,0],[1,1,0,0,1,1],[0,1,0,0,1,0]]
    for r, row in enumerate(pat):
        for c, bit in enumerate(row):
            if bit:
                d.rectangle([px0+c*cs, py0+r*cs, px0+(c+1)*cs, py0+(r+1)*cs], fill=CHARCOAL)
    for rx in range(x0+34, x1-34, 26):
        d.rectangle([rx, y0+330, rx+11, y1-10], fill=(116, 124, 134))

    # (3,3) Heel side: crosshair
    x0, y0, x1, y1 = tb(3, 3)
    d.rectangle([x0, y0, x1, y1], fill=HEEL_GREY)
    d.line([(x0+96, y0+230), (x0+416, y0+230)], fill=CHARCOAL, width=13)
    d.line([(x0+256, y0+70), (x0+256, y0+390)], fill=CHARCOAL, width=13)
    return img, None

if __name__ == "__main__":
    for side in ("L", "R"):
        img, ink = cape_panel(side, +1.0 if side == "L" else -1.0)
        save_with_rough(img, f"cape_{'left' if side=='L' else 'right'}", ink, base_rough=118, ink_rough=205)
    for name, fn, br in [("helmet_tex", helmet, 95), ("backpack_tex", backpack, 165),
                         ("torso_atlas", torso, 120), ("limbs_boots_atlas", limbs, 125)]:
        img, ink = fn()
        save_with_rough(img, name, ink, base_rough=br, ink_rough=200)
    print("Textures v3 written:", sorted(os.listdir(OUT_DIR)))
