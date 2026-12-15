import os
import math
from PIL import Image, ImageDraw, ImageFont

GRAFT_DIR = "/Users/admin/Library/Application Support/graft/roots/6ada5cd5d934485c84816ba422ee0e06/mounts/sentinel"
OUT_DIR = os.path.join(GRAFT_DIR, "art/textures/sentinel")
os.makedirs(OUT_DIR, exist_ok=True)

# Rich, saturated Marathon Sentinel colors (tuned for accurate PBR response under studio lighting)
COBALT       = (8, 15, 206)       # deep rich Marathon royal cobalt
DARK_NAVY    = (10, 22, 68)       # deep midnight navy
DARK_COBALT  = (11, 20, 140)      # lower ribcage mid-cobalt
CHARCOAL     = (14, 18, 24)       # matte tactical black-charcoal
BLACK        = (6, 8, 12)         # graphic ink black
PALE_YELLOW  = (208, 220, 114)    # crisp Marathon pale acid-yellow (won't blow out!)
WHITE        = (228, 233, 240)    # crisp graphic off-white
SILVER       = (196, 204, 214)    # helmet dome silver-grey
HEEL_GREY    = (156, 166, 178)    # boot heel light grey
GLOVE_GREY   = (92, 102, 112)     # cool glove grey
POUCH_GREY   = (168, 176, 186)    # thigh pouch metallic grey

def get_font(size, bold=True, mono=False):
    candidates = [
        ("/System/Library/Fonts/Menlo.ttc", 1 if bold else 0),
        ("/System/Library/Fonts/Courier.ttc", 1 if bold else 0),
    ] if mono else [
        ("/System/Library/Fonts/HelveticaNeue.ttc", 1 if bold else 0),
        ("/System/Library/Fonts/Helvetica.ttc", 1 if bold else 0),
        ("/System/Library/Fonts/Avenir Next.ttc", 0),
    ]
    for path, idx in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size, index=idx)
            except Exception:
                try:
                    return ImageFont.truetype(path, size)
                except Exception:
                    pass
    return ImageFont.load_default()

def draw_centered_text(draw, xy, text, font, fill):
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text((xy[0] - tw / 2 - bbox[0], xy[1] - th / 2 - bbox[1]), text, font=font, fill=fill)

# Cape panel surface aspect ratio is ~0.68m wide (u) by ~1.08m tall (v) -> u is compressed by ~0.63 relative to v!
# So to appear as a PERFECT SQUARE + PERFECT CIRCLE on the 3D cape, we stretch horizontal X by 1.55x in UV space!
def draw_yellow_circle_badge(draw, cx, cy, size_v, aspect_x=1.55):
    hv = size_v // 2
    hu = int(hv * aspect_x)
    lw = max(3, size_v // 32)
    draw.rectangle([cx - hu, cy - hv, cx + hu, cy + hv], fill=PALE_YELLOW, outline=BLACK, width=lw)
    rv = int(size_v * 0.36)
    ru = int(rv * aspect_x)
    draw.ellipse([cx - ru, cy - rv, cx + ru, cy + rv], outline=BLACK, width=max(4, size_v // 26))

def draw_feng_glyph(draw, cx, cy, w, h, color):
    bar_h = int(h * 0.145)
    spine_w = int(w * 0.19)
    draw.rectangle([cx - spine_w // 2, cy - h // 2, cx + spine_w // 2, cy + h // 2], fill=color)
    for by, bw in [
        (cy - int(h * 0.27), int(w * 0.88)),
        (cy - int(h * 0.01), int(w * 0.70)),
        (cy + int(h * 0.25), int(w * 0.98)),
    ]:
        draw.rectangle([cx - bw // 2, by - bar_h // 2, cx + bw // 2, by + bar_h // 2], fill=color)

def draw_inv_t_glyph(draw, cx, cy, w, h, color):
    draw.rectangle([cx - int(w * 0.44), cy - int(h * 0.42), cx + int(w * 0.44), cy - int(h * 0.20)], fill=color)
    draw.rectangle([cx - int(w * 0.22), cy - int(h * 0.42), cx + int(w * 0.04), cy + int(h * 0.44)], fill=color)
    draw.rectangle([cx + int(w * 0.16), cy - int(h * 0.20), cx + int(w * 0.42), cy + int(h * 0.14)], fill=color)
    draw.rectangle([cx - int(w * 0.05), cy + int(h * 0.14), cx + int(w * 0.30), cy + int(h * 0.36)], fill=color)

def draw_back_psi_glyph(draw, cx, cy, w, h, color):
    t = int(w * 0.16)
    draw.rectangle([cx - t // 2, cy - int(h * 0.40), cx + t // 2, cy + int(h * 0.46)], fill=color)
    dot_w = int(w * 0.18)
    dot_h = int(h * 0.17)
    draw.rectangle([cx - int(w * 0.28) - dot_w // 2, cy - int(h * 0.45), cx - int(w * 0.28) + dot_w // 2, cy - int(h * 0.45) + dot_h], fill=color)
    draw.rectangle([cx + int(w * 0.28) - dot_w // 2, cy - int(h * 0.45), cx + int(w * 0.28) + dot_w // 2, cy - int(h * 0.45) + dot_h], fill=color)
    draw.rectangle([cx - int(w * 0.46), cy - int(h * 0.20), cx - int(w * 0.46) + t, cy + int(h * 0.08)], fill=color)
    draw.rectangle([cx + int(w * 0.46) - t, cy - int(h * 0.20), cx + int(w * 0.46), cy + int(h * 0.08)], fill=color)
    draw.rounded_rectangle([cx - int(w * 0.46), cy - int(h * 0.04), cx + int(w * 0.46), cy + int(h * 0.14)], radius=int(dot_h * 0.5), fill=color)
    draw.rectangle([cx - int(w * 0.46) + t, cy - int(h * 0.20), cx - t // 2, cy - int(h * 0.01)], fill=COBALT)
    draw.rectangle([cx + t // 2, cy - int(h * 0.20), cx + int(w * 0.46) - t, cy - int(h * 0.01)], fill=COBALT)
    draw.rectangle([cx - int(w * 0.40), cy + int(h * 0.25), cx + int(w * 0.40), cy + int(h * 0.25) + int(h * 0.14)], fill=color)

def draw_chest_glyph(draw, cx, cy, w, h, color):
    t = int(w * 0.19)
    draw.rectangle([cx - t // 2, cy - int(h * 0.34), cx + t // 2, cy + int(h * 0.48)], fill=color)
    dot = int(w * 0.20)
    draw.rectangle([cx - int(w * 0.32), cy - int(h * 0.48), cx - int(w * 0.32) + dot, cy - int(h * 0.48) + dot], fill=color)
    draw.rectangle([cx + int(w * 0.12), cy - int(h * 0.48), cx + int(w * 0.12) + dot, cy - int(h * 0.48) + dot], fill=color)
    sdot = int(w * 0.16)
    draw.rectangle([cx - int(w * 0.48), cy - int(h * 0.14), cx - int(w * 0.48) + sdot, cy - int(h * 0.14) + sdot], fill=color)
    draw.rectangle([cx + int(w * 0.26), cy - int(h * 0.30), cx + int(w * 0.46), cy + int(h * 0.06)], fill=color)
    draw.rounded_rectangle([cx - t // 2, cy - int(h * 0.06), cx + int(w * 0.46), cy + int(h * 0.12)], radius=int(t * 0.5), fill=color)
    draw.rectangle([cx + t // 2, cy - int(h * 0.26), cx + int(w * 0.26), cy - int(h * 0.04)], fill=COBALT)
    draw.rectangle([cx - int(w * 0.42), cy + int(h * 0.22), cx + int(w * 0.42), cy + int(h * 0.22) + int(h * 0.14)], fill=color)

def draw_target_sq(draw, cx, cy, size, color):
    h = size // 2
    lw = max(4, size // 7)
    draw.rectangle([cx - h, cy - h, cx + h, cy + h], outline=color, width=lw)
    ih = int(size * 0.16)
    draw.rectangle([cx - ih, cy - ih, cx + ih, cy + ih], fill=color)

def draw_crosshair(draw, cx, cy, size, color, lw=6):
    h = size // 2
    draw.line([(cx - h, cy), (cx + h, cy)], fill=color, width=lw)
    draw.line([(cx, cy - h), (cx, cy + h)], fill=color, width=lw)

# ==============================================================================
# 1 & 2. CAPE LEFT & CAPE RIGHT (2048 x 2048 each, aspect-corrected!)
# ==============================================================================
def build_cape_textures():
    W, H = 2048, 2048
    # Combined centered black back Psi glyph (wide enough to look exact across the split!)
    psi_canvas = Image.new("RGB", (W, H), COBALT)
    psi_draw = ImageDraw.Draw(psi_canvas)
    draw_back_psi_glyph(psi_draw, W // 2, int(H * 0.43), int(W * 0.68), int(H * 0.27), BLACK)

    # --- LEFT CAPE (drawn in natural viewer orientation: x=0 front, x=W spine, then flipped!) ---
    nat_l = Image.new("RGB", (W, H), COBALT)
    dnl = ImageDraw.Draw(nat_l)

    # HUGE BLACK UPRIGHT STACKED U / E / S / C wrapping boldly from front-left around outer-left into back-left!
    big_font = get_font(560, bold=True)
    for ch, y_frac in [("U", 0.21), ("E", 0.43), ("S", 0.65), ("C", 0.87)]:
        tmp = Image.new("RGBA", (850, 680), (0, 0, 0, 0))
        draw_centered_text(ImageDraw.Draw(tmp), (425, 340), ch, big_font, BLACK + (255,))
        # Aspect-stretched horizontally so it looks HUGE and chunky in both Left Side AND Back views!
        tmp = tmp.resize((1340, 515), Image.LANCZOS)
        nat_l.paste(tmp, (int(W * 0.42) - tmp.width // 2, int(H * y_frac) - tmp.height // 2), tmp)

    # Left half of back Psi glyph on spine side (x near W)
    psi_l = psi_canvas.crop((int(W * 0.08), 0, W // 2, H))
    nat_l.paste(psi_l, (W - psi_l.width, 0))

    # Perfect aspect-corrected yellow square badges!
    # 1. Outer Left Shoulder badge (over top-left of U in 03_side_l.png)
    draw_yellow_circle_badge(dnl, int(W * 0.34), int(H * 0.18), 134, aspect_x=1.55)
    # 2. Outer Left Bottom Hem yellow tab (over bottom-left of C)
    dnl.rectangle([int(W * 0.14), int(H * 0.87), int(W * 0.31), int(H * 0.96)], fill=PALE_YELLOW)
    # 3. Upper Back yellow badge
    draw_yellow_circle_badge(dnl, int(W * 0.74), int(H * 0.31), 124, aspect_x=1.55)
    # 4. Lower Back yellow badge
    draw_yellow_circle_badge(dnl, int(W * 0.70), int(H * 0.66), 118, aspect_x=1.55)
    # 5. Bottom Back BIG WHITE 丰 GLYPH (aspect-stretched so it reads chunky & iconic like 04_back.png!)
    draw_feng_glyph(dnl, int(W * 0.83), int(H * 0.84), 400, 310, WHITE)
    # 6. Rear-hem small white tick dashes
    for dy in [0.76, 0.81, 0.86, 0.91, 0.95]:
        dnl.rectangle([int(W * 0.54), int(H * dy), int(W * 0.57), int(H * (dy + 0.028))], fill=WHITE)

    img_l = nat_l.transpose(Image.FLIP_LEFT_RIGHT)
    img_l.save(os.path.join(OUT_DIR, "cape_left.png"))

    # --- RIGHT CAPE (x=0 spine, x=W front edge, NO flip needed!) ---
    img_r = Image.new("RGB", (W, H), COBALT)
    dr = ImageDraw.Draw(img_r)

    psi_r = psi_canvas.crop((W // 2, 0, int(W * 0.92), H))
    img_r.paste(psi_r, (0, 0))

    # 1. Upper Right Shoulder badge + crisp white "0158" directly underneath!
    draw_yellow_circle_badge(dr, int(W * 0.66), int(H * 0.18), 134, aspect_x=1.55)
    # Render "0158" slightly stretched horizontally to counter UV aspect compression
    t0158 = Image.new("RGBA", (300, 90), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(t0158), (150, 45), "0158", get_font(60, bold=True, mono=True), WHITE + (255,))
    t0158 = t0158.resize((int(300 * 1.45), 90), Image.LANCZOS)
    img_r.paste(t0158, (int(W * 0.66) - t0158.width // 2, int(H * 0.255) - 45), t0158)

    # 2. Lower Right Front-edge yellow tab
    dr.rectangle([int(W * 0.80), int(H * 0.87), int(W * 0.97), int(H * 0.96)], fill=PALE_YELLOW)
    # 3. Upper Back yellow badge
    draw_yellow_circle_badge(dr, int(W * 0.26), int(H * 0.31), 124, aspect_x=1.55)
    # 4. Lower Back yellow badge
    draw_yellow_circle_badge(dr, int(W * 0.30), int(H * 0.66), 118, aspect_x=1.55)
    # 5. Micro white 3-line technical text block right above lower-back badge
    f_micro = get_font(26, bold=True, mono=True)
    dr.text((int(W * 0.17), int(H * 0.545)), "492X9 - 2450849", font=f_micro, fill=WHITE)
    dr.text((int(W * 0.17), int(H * 0.563)), "TT576  900E28", font=f_micro, fill=WHITE)
    dr.text((int(W * 0.17), int(H * 0.581)), "B8 P0C 840387", font=f_micro, fill=WHITE)
    # 6. Bottom Back BIG WHITE 丰 GLYPH
    draw_feng_glyph(dr, int(W * 0.17), int(H * 0.84), 400, 310, WHITE)
    # 7. Rear-hem small white tick dashes
    for dy in [0.76, 0.81, 0.86, 0.91, 0.95]:
        dr.rectangle([int(W * 0.43), int(H * dy), int(W * 0.46), int(H * (dy + 0.028))], fill=WHITE)

    img_r.save(os.path.join(OUT_DIR, "cape_right.png"))
    print("Generated aspect-corrected cape_left.png & cape_right.png")

# ==============================================================================
# 3. HELMET TEXTURE (2048 x 1024 — higher bold "ABD" clearly visible in back view!)
# ==============================================================================
def build_helmet_texture():
    W, H = 2048, 1024
    img = Image.new("RGB", (W, H), DARK_NAVY)
    d = ImageDraw.Draw(img)

    crown_y = int(H * 0.44)
    d.rectangle([0, 0, W, crown_y], fill=SILVER)
    for xf in [0.12, 0.22, 0.34, 0.66, 0.78, 0.88]:
        d.line([(int(W * xf), 0), (int(W * xf), crown_y)], fill=CHARCOAL, width=5)
    d.line([(0, crown_y), (W, crown_y)], fill=CHARCOAL, width=6)

    d.polygon([
        (int(W * 0.15), crown_y), (int(W * 0.23), int(H * 0.33)),
        (int(W * 0.77), int(H * 0.33)), (int(W * 0.85), crown_y),
        (int(W * 0.85), H), (int(W * 0.15), H)
    ], fill=DARK_NAVY)

    sw = int(W * 0.082)
    d.rectangle([W // 2 - sw // 2, 0, W // 2 + sw // 2, int(H * 0.85)], fill=CHARCOAL)
    d.rectangle([W // 2 - 12, 0, W // 2 + 12, int(H * 0.12)], fill=COBALT)
    d.rectangle([0, 0, sw // 2, int(H * 0.32)], fill=CHARCOAL)
    d.rectangle([W - sw // 2, 0, W, int(H * 0.32)], fill=CHARCOAL)
    d.rectangle([0, 0, 12, int(H * 0.28)], fill=COBALT)
    d.rectangle([W - 12, 0, W, int(H * 0.28)], fill=COBALT)

    # BOLD, HIGH VERTICAL WHITE "ABD" clearly readable on back crown (08_back_upper.png!)
    f_abd = get_font(94, bold=True)
    for ch, yf in [("A", 0.16), ("B", 0.27), ("D", 0.38)]:
        draw_centered_text(d, (W // 2, int(H * yf)), ch, f_abd, WHITE)

    # Left side (u=0.25): bold white "K"
    draw_centered_text(d, (int(W * 0.26), int(H * 0.46)), "K", get_font(132, bold=True), WHITE)
    f_spec = get_font(22, bold=True, mono=True)
    for i, txt in enumerate(["R 255", "G 255", "B 255"]):
        d.text((int(W * 0.145), int(H * (0.23 + i * 0.036))), txt, font=f_spec, fill=(80, 88, 98))

    # Right side (u=0.75): crisp white "UESC"
    draw_centered_text(d, (int(W * 0.74), int(H * 0.41)), "UESC", get_font(62, bold=True), WHITE)
    d.text((int(W * 0.80), int(H * 0.56)), "03 //", font=get_font(22, bold=True, mono=True), fill=(140, 155, 185))

    d.rectangle([0, int(H * 0.42), int(W * 0.15), int(H * 0.54)], fill=CHARCOAL)
    d.rectangle([int(W * 0.85), int(H * 0.42), W, int(H * 0.54)], fill=CHARCOAL)

    img.save(os.path.join(OUT_DIR, "helmet_tex.png"))
    print("Generated helmet_tex.png")

# ==============================================================================
# 4. BACKPACK TEXTURE ATLAS (2048 x 2048)
# ==============================================================================
def build_backpack_atlas():
    W, H = 2048, 2048
    img = Image.new("RGB", (W, H), PALE_YELLOW)
    d = ImageDraw.Draw(img)

    # Q0: Center Main Pack Back Face (0..1024, 0..1024)
    for sx in [90, 210, 760, 880]:
        d.rectangle([sx, 0, sx + 55, 110], fill=BLACK)
    f_c1 = get_font(56, bold=True)
    d.text((38, 122), "C-1", font=f_c1, fill=BLACK)
    d.text((860, 122), "C-1", font=f_c1, fill=BLACK)
    d.rectangle([235, 120, 445, 215], fill=BLACK)
    d.rectangle([579, 120, 789, 215], fill=BLACK)
    d.rectangle([380, 120, 644, 520], fill=BLACK)
    d.rectangle([235, 215, 380, 435], fill=PALE_YELLOW)
    d.rectangle([644, 215, 789, 435], fill=PALE_YELLOW)
    d.rectangle([235, 435, 445, 520], fill=BLACK)
    d.rectangle([579, 435, 789, 520], fill=BLACK)
    d.line([(0, 340), (1024, 340)], fill=CHARCOAL, width=8)
    d.line([(0, 565), (1024, 565)], fill=CHARCOAL, width=8)
    f_lbl = get_font(58, bold=True)
    d.text((32, 492), "chg.", font=f_lbl, fill=BLACK)
    d.text((832, 492), "Div.", font=f_lbl, fill=BLACK)
    haz = Image.new("RGB", (1024, 454), PALE_YELLOW)
    dh = ImageDraw.Draw(haz)
    for offset in range(-600, 900, 96):
        dh.polygon([
            (offset, 0), (offset + 48, 0),
            (offset + 230 + 48, 227), (offset + 48, 454),
            (offset, 454), (offset + 230, 227)
        ], fill=BLACK)
    left_haz = haz.crop((0, 0, 512, 454))
    img.paste(left_haz, (0, 570))
    img.paste(left_haz.transpose(Image.FLIP_LEFT_RIGHT), (512, 570))
    d.rectangle([0, 965, 1024, 1024], fill=BLACK)

    # Q1: Wing Pod Face (U | E / S | C crosshair)
    qx, qy = 1024, 0
    d.rectangle([qx, qy, qx + 1024, qy + 1024], fill=PALE_YELLOW, outline=CHARCOAL, width=16)
    d.line([(qx + 512, qy + 95), (qx + 512, qy + 929)], fill=BLACK, width=20)
    d.line([(qx + 95, qy + 512), (qx + 929, qy + 512)], fill=BLACK, width=20)
    f_wing = get_font(230, bold=True)
    draw_centered_text(d, (qx + 256, qy + 256), "U", f_wing, BLACK)
    draw_centered_text(d, (qx + 768, qy + 256), "E", f_wing, BLACK)
    draw_centered_text(d, (qx + 256, qy + 768), "S", f_wing, BLACK)
    draw_centered_text(d, (qx + 768, qy + 768), "C", f_wing, BLACK)

    # Q2: Main Pack Side Face
    qx, qy = 0, 1024
    d.rectangle([qx, qy, qx + 1024, qy + 1024], fill=PALE_YELLOW)
    d.rounded_rectangle([qx + 140, qy + 130, qx + 560, qy + 390], radius=45, fill=(96, 108, 86), outline=CHARCOAL, width=10)
    d.rectangle([qx + 60, qy + 530, qx + 964, qy + 635], fill=BLACK)
    d.rectangle([qx + 60, qy + 735, qx + 964, qy + 840], fill=BLACK)
    d.rectangle([qx, qy + 940, qx + 1024, qy + 1024], fill=BLACK)

    # Q3: Top Striped Edge / "257" Fin Tab (also bottom-right corner is pure solid PALE_YELLOW for clean side faces)
    qx, qy = 1024, 1024
    d.rectangle([qx, qy, qx + 1024, qy + 1024], fill=PALE_YELLOW)
    draw_centered_text(d, (qx + 512, qy + 340), "257", get_font(260, bold=True), BLACK)
    d.rectangle([qx + 140, qy + 620, qx + 884, qy + 700], fill=BLACK)
    d.rectangle([qx + 140, qy + 760, qx + 884, qy + 840], fill=BLACK)

    img.save(os.path.join(OUT_DIR, "backpack_tex.png"))
    print("Generated backpack_tex.png")

# ==============================================================================
# 5. TORSO & CHEST ARMOR ATLAS (2048 x 2048, 4x4 tiles)
# ==============================================================================
def build_torso_atlas():
    W, H = 2048, 2048
    T = 512
    img = Image.new("RGB", (W, H), COBALT)
    d = ImageDraw.Draw(img)

    def tile_box(col, row):
        return (col * T, row * T, (col + 1) * T, (row + 1) * T)

    # (0,0): Center Sternum ("2R2" + Marathon stylized chest glyph)
    x0, y0, x1, y1 = tile_box(0, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_centered_text(d, (x0 + 256, y0 + 58), "2R2", get_font(54, bold=True), DARK_NAVY)
    draw_chest_glyph(d, x0 + 256, y0 + 286, 360, 350, SILVER)

    # (1,0): Right Pec (white "+" crosshair + vertical black "257")
    x0, y0, x1, y1 = tile_box(1, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_crosshair(d, x0 + 145, y0 + 270, 220, WHITE, lw=8)
    tmp = Image.new("RGBA", (400, 150), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(tmp), (200, 75), "257", get_font(124, bold=True), BLACK + (255,))
    tmp = tmp.rotate(90, expand=True)
    img.paste(tmp, (x0 + 340, y0 + 80), tmp)

    # (2,0): Left Pec (black target 回 + white "+" crosshair)
    x0, y0, x1, y1 = tile_box(2, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_target_sq(d, x0 + 130, y0 + 280, 145, BLACK)
    draw_crosshair(d, x0 + 365, y0 + 270, 220, WHITE, lw=8)

    # (3,0): Shoulder-Strap Tab (inverted-T glyph)
    x0, y0, x1, y1 = tile_box(3, 0)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_inv_t_glyph(d, x0 + 256, y0 + 256, 310, 310, SILVER)

    # (0,1): Right Waist ("R—")
    x0, y0, x1, y1 = tile_box(0, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_centered_text(d, (x0 + 190, y0 + 256), "R", get_font(310, bold=True), SILVER)
    d.rectangle([x0 + 330, y0 + 240, x0 + 506, y0 + 272], fill=SILVER)

    # (1,1): Left Waist ("—S")
    x0, y0, x1, y1 = tile_box(1, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0 + 6, y0 + 240, x0 + 180, y0 + 272], fill=SILVER)
    draw_centered_text(d, (x0 + 322, y0 + 256), "S", get_font(310, bold=True), SILVER)

    # (2,1): Waist Outer Side (black 回 + white checker)
    x0, y0, x1, y1 = tile_box(2, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_target_sq(d, x0 + 220, y0 + 256, 220, BLACK)
    for r in range(4):
        for c in range(2):
            if (r + c) % 2 == 0:
                d.rectangle([x0 + 410 + c * 46, y0 + 80 + r * 86, x0 + 456 + c * 46, y0 + 166 + r * 86], fill=WHITE)

    # (3,1): Curved Waist Hose ("UESC" — crisp & properly oriented!)
    x0, y0, x1, y1 = tile_box(3, 1)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_centered_text(d, (x0 + 256, y0 + 256), "UESC", get_font(126, bold=True), WHITE)

    # (0,2): Pelvis Codpiece ("D")
    x0, y0, x1, y1 = tile_box(0, 2)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0 + 242, y0 + 40, x0 + 270, y0 + 215], fill=SILVER)
    draw_centered_text(d, (x0 + 256, y0 + 335), "D", get_font(148, bold=True), SILVER)

    # (1,2): Chin Collar Plate ("MT. ->")
    x0, y0, x1, y1 = tile_box(1, 2)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    draw_centered_text(d, (x0 + 256, y0 + 256), "MT. ->", get_font(118, bold=True), SILVER)

    # (2,2): Lower Ribcage Curved Plate (diagonal "UESC")
    x0, y0, x1, y1 = tile_box(2, 2)
    d.rectangle([x0, y0, x1, y1], fill=DARK_COBALT)
    tmp = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(tmp), (256, 256), "UESC", get_font(108, bold=True), SILVER + (255,))
    tmp = tmp.rotate(24, expand=False)
    img.paste(tmp, (x0, y0), tmp)

    # (3,2): Pec Side Face (white "+" crosshair + dark block)
    x0, y0, x1, y1 = tile_box(3, 2)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    draw_crosshair(d, x0 + 280, y0 + 256, 300, WHITE, lw=8)
    d.rectangle([x0 + 20, y0 + 180, x0 + 115, y0 + 340], fill=CHARCOAL)

    # (0,3): Neck Front Collar ("A")
    x0, y0, x1, y1 = tile_box(0, 3)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    draw_centered_text(d, (x0 + 256, y0 + 310), "A", get_font(110, bold=True), SILVER)

    # (1,3) PURE COBALT, (2,3) PURE DARK NAVY, (3,3) PURE CHARCOAL (dedicated solid side-face tiles!)
    d.rectangle(tile_box(1, 3), fill=COBALT)
    d.rectangle(tile_box(2, 3), fill=DARK_NAVY)
    d.rectangle(tile_box(3, 3), fill=CHARCOAL)

    img.save(os.path.join(OUT_DIR, "torso_atlas.png"))
    print("Generated torso_atlas.png")

# ==============================================================================
# 6. LIMBS & BOOTS ATLAS (2048 x 2048, 4x4 tiles — with guaranteed clean solid corner pixels!)
# ==============================================================================
def build_limbs_boots_atlas():
    W, H = 2048, 2048
    T = 512
    img = Image.new("RGB", (W, H), DARK_NAVY)
    d = ImageDraw.Draw(img)

    def tile_box(col, row):
        return (col * T, row * T, (col + 1) * T, (row + 1) * T)

    # (0,0): Right Upper Arm (charcoal + tiny vertical white spec text)
    x0, y0, x1, y1 = tile_box(0, 0)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    tmp = Image.new("RGBA", (400, 120), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(tmp), (200, 60), "C-3419 //", get_font(38, bold=True, mono=True), SILVER + (255,))
    tmp = tmp.rotate(90, expand=True)
    img.paste(tmp, (x0 + 195, y0 + 55), tmp)

    # (1,0): Left Upper Arm (charcoal + crisp white "+" crosshair)
    x0, y0, x1, y1 = tile_box(1, 0)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    draw_crosshair(d, x0 + 256, y0 + 256, 260, SILVER, lw=8)

    # (2,0): Right Forearm Front ("N1" + O)
    x0, y0, x1, y1 = tile_box(2, 0)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    draw_centered_text(d, (x0 + 256, y0 + 235), "N1", get_font(128, bold=True), SILVER)
    d.ellipse([x0 + 214, y0 + 345, x0 + 298, y0 + 429], outline=SILVER, width=8)

    # (3,0): Left Forearm Front ("N2" + O)
    x0, y0, x1, y1 = tile_box(3, 0)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    draw_centered_text(d, (x0 + 256, y0 + 235), "N2", get_font(128, bold=True), SILVER)
    d.ellipse([x0 + 214, y0 + 345, x0 + 298, y0 + 429], outline=SILVER, width=8)

    # (0,1): Right Forearm Outer Side (bold white diagonal "UESC")
    x0, y0, x1, y1 = tile_box(0, 1)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    tmp = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(tmp), (256, 256), "UESC", get_font(135, bold=True), SILVER + (255,))
    tmp = tmp.rotate(-68, expand=False)
    img.paste(tmp, (x0, y0), tmp)

    # (1,1): Left Glove Back (cool grey + bold white "6")
    x0, y0, x1, y1 = tile_box(1, 1)
    d.rectangle([x0, y0, x1, y1], fill=GLOVE_GREY)
    draw_centered_text(d, (x0 + 256, y0 + 265), "6", get_font(340, bold=True), WHITE)

    # (2,1): Right Hip Cuff ("<- <- <-")
    x0, y0, x1, y1 = tile_box(2, 1)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    draw_centered_text(d, (x0 + 256, y0 + 256), "<-  <-  <-", get_font(62, bold=True, mono=True), SILVER)

    # (3,1): Right Thigh Outer Side Pouch ("UE / SC / *")
    x0, y0, x1, y1 = tile_box(3, 1)
    d.rectangle([x0, y0, x1, y1], fill=POUCH_GREY)
    draw_centered_text(d, (x0 + 256, y0 + 95), "UE", get_font(132, bold=True), CHARCOAL)
    draw_centered_text(d, (x0 + 256, y0 + 210), "SC", get_font(132, bold=True), CHARCOAL)
    acx, acy, ar = x0 + 256, y0 + 375, 92
    for ang_i in range(4):
        ang = ang_i * math.pi / 4.0
        dx, dy = int(ar * math.cos(ang)), int(ar * math.sin(ang))
        d.line([(acx - dx, acy - dy), (acx + dx, acy + dy)], fill=BLACK, width=22)

    # (0,2): Right Thigh Front Cobalt Strap
    x0, y0, x1, y1 = tile_box(0, 2)
    d.rectangle([x0, y0, x1, y1], fill=COBALT)
    d.rectangle([x0, y0 + 210, x1, y0 + 310], fill=DARK_NAVY)
    draw_inv_t_glyph(d, x0 + 256, y0 + 125, 210, 195, BLACK)

    # (1,2): Left Thigh Black Front Strap (white inv-T + vertical "ATD://443")
    x0, y0, x1, y1 = tile_box(1, 2)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    draw_inv_t_glyph(d, x0 + 256, y0 + 92, 195, 140, SILVER)
    tmp = Image.new("RGBA", (320, 120), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(tmp), (160, 60), "ATD://443", get_font(54, bold=True, mono=True), SILVER + (255,))
    tmp = tmp.rotate(-90, expand=True)
    img.paste(tmp, (x0 + 196, y0 + 182), tmp)

    # (2,2): Right Knee ("N3") & (3,2): Left Knee ("N4")
    x0, y0, x1, y1 = tile_box(2, 2)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    draw_centered_text(d, (x0 + 256, y0 + 256), "N3", get_font(170, bold=True), SILVER)

    x0, y0, x1, y1 = tile_box(3, 2)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    draw_centered_text(d, (x0 + 256, y0 + 256), "N4", get_font(170, bold=True), SILVER)

    # (0,3): Left Shin Giant Graphic ("DG")
    x0, y0, x1, y1 = tile_box(0, 3)
    d.rectangle([x0, y0, x1, y1], fill=DARK_NAVY)
    tmp = Image.new("RGBA", (480, 340), (0, 0, 0, 0))
    draw_centered_text(ImageDraw.Draw(tmp), (240, 170), "DG", get_font(285, bold=True), (168, 178, 190, 255))
    tmp = tmp.rotate(-90, expand=True)
    img.paste(tmp, (x0 + 86, y0 + 16), tmp)

    # (1,3): Boot Front Instep Pixel Pattern
    x0, y0, x1, y1 = tile_box(1, 3)
    d.rectangle([x0, y0, x1, y1], fill=CHARCOAL)
    ps = 74
    gx = x0 + 256 - int(ps * 1.5)
    gy = y0 + 230
    d.rectangle([gx + ps, gy, gx + 2 * ps, gy + ps], fill=SILVER)
    d.rectangle([gx, gy + ps, gx + ps, gy + 2 * ps], fill=SILVER)
    d.rectangle([gx + 2 * ps, gy + ps, gx + 3 * ps, gy + 2 * ps], fill=SILVER)
    d.rectangle([gx, gy + 2 * ps, gx + ps, gy + 3 * ps], fill=SILVER)
    d.rectangle([gx + 2 * ps, gy + 2 * ps, gx + 3 * ps, gy + 3 * ps], fill=SILVER)
    d.rectangle([gx + ps + 12, gy + 2 * ps + 10, gx + 2 * ps - 12, gy + 3 * ps], fill=PALE_YELLOW)

    # (2,3): Boot Rear Heel Block — BACK FACE
    x0, y0, x1, y1 = tile_box(2, 3)
    d.rectangle([x0, y0, x1, y1], fill=HEEL_GREY)
    cs = 68
    px0 = x0 + (T - 6 * cs) // 2
    py0 = y0 + 48
    pattern = [
        [0, 1, 1, 1, 1, 0],
        [0, 0, 1, 1, 0, 0],
        [1, 1, 0, 0, 1, 1],
        [0, 1, 0, 0, 1, 0],
    ]
    for r, row_bits in enumerate(pattern):
        for c, bit in enumerate(row_bits):
            if bit:
                d.rectangle([px0 + c * cs, py0 + r * cs, px0 + (c + 1) * cs, py0 + (r + 1) * cs], fill=CHARCOAL)
    for rx in range(x0 + 36, x1 - 36, 28):
        d.rectangle([rx, y0 + 345, rx + 12, y1 - 12], fill=(116, 124, 134))

    # (3,3): Boot Rear Heel Block — SIDE FACE
    x0, y0, x1, y1 = tile_box(3, 3)
    d.rectangle([x0, y0, x1, y1], fill=HEEL_GREY)
    draw_crosshair(d, x0 + 256, y0 + 230, 320, CHARCOAL, lw=12)

    img.save(os.path.join(OUT_DIR, "limbs_boots_atlas.png"))
    print("Generated limbs_boots_atlas.png")

if __name__ == "__main__":
    build_cape_textures()
    build_helmet_texture()
    build_backpack_atlas()
    build_torso_atlas()
    build_limbs_boots_atlas()
    print("ALL PASS 2 SENTINEL TEXTURES GENERATED")
