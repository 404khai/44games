"""Compose the WARDEN proof sheets into the crew renders folder."""
import os, json
from PIL import Image, ImageDraw, ImageFont

SHOTS = os.path.expanduser("~/.capy/work/pp1/shots")
OUT = os.path.expanduser("~/.capy/artifacts/captain-andre/renders/CAPY-10")
REF = "/Users/admin/Developer/44games/references"
FONTS = "/Users/admin/Developer/44games/game/assets/ui/fonts"
os.makedirs(OUT, exist_ok=True)

BG = (12, 14, 18)
INK = (230, 232, 227)
ACC = (255, 106, 26)


def font(sz, bold=True):
    p = os.path.join(FONTS, "SairaExtraCondensed-Bold.ttf" if bold else "SpaceMono-Regular.ttf")
    return ImageFont.truetype(p, sz)


def mono(sz):
    return ImageFont.truetype(os.path.join(FONTS, "SpaceMono-Bold.ttf"), sz)


def sheet(names, path, cols=None, label=None, pad=10, title=None):
    ims = [Image.open(os.path.join(SHOTS, n)) for n in names]
    cols = cols or len(ims)
    rows = (len(ims) + cols - 1) // cols
    cw = max(i.width for i in ims)
    ch = max(i.height for i in ims)
    top = 54 if title else 0
    W = cols * (cw + pad) + pad
    H = rows * (ch + pad) + pad + top
    out = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(out)
    if title:
        d.text((pad + 4, 10), title, font=font(34), fill=INK)
        d.rectangle([pad + 4, 46, W - pad, 48], fill=ACC)
    for i, im in enumerate(ims):
        r, c = divmod(i, cols)
        x = pad + c * (cw + pad) + (cw - im.width) // 2
        y = top + pad + r * (ch + pad)
        out.paste(im, (x, y))
    out.save(os.path.join(OUT, path))
    print("wrote", path, out.size)


def side_by_side(name_file, ref_file, path, title, ref_box=None):
    a = Image.open(os.path.join(SHOTS, name_file))
    b = Image.open(os.path.join(REF, ref_file)).convert("RGB")
    if ref_box:
        b = b.crop(ref_box)
    h = max(a.height, b.height)
    a = a.resize((int(a.width * h / a.height), h), Image.LANCZOS)
    b = b.resize((int(b.width * h / b.height), h), Image.LANCZOS)
    W = a.width + b.width + 30
    out = Image.new("RGB", (W, h + 54), BG)
    d = ImageDraw.Draw(out)
    d.text((10, 10), title, font=font(30), fill=INK)
    out.paste(a, (10, 50))
    out.paste(b, (a.width + 20, 50))
    out.save(os.path.join(OUT, path))
    print("wrote", path, out.size)


ARCH = [('id_officer', 'ID OFFICER // WD-00 AUTHORITY'),
        ('scout', 'SCOUT // WD-02'),
        ('gunner', 'HEAVY GUNNER // WD-05'),
        ('marksman', 'MARKSMAN // WD-08')]

if __name__ == "__main__":
    for a, label in ARCH:
        sheet(["%s_tpose_front_0.png" % a, "%s_tpose_side_90.png" % a,
               "%s_tpose_back_180.png" % a, "%s_tpose_threequarter_38.png" % a],
              "turnaround_%s.png" % a, title=label)
        rigs = ["%s_squat_0_0.png" % a, "%s_squat_40_40.png" % a,
                "%s_overhead_0_0.png" % a, "%s_overhead_40_40.png" % a,
                "%s_aim_0_0.png" % a, "%s_aim_45_45.png" % a]
        sheet([r for r in rigs if os.path.exists(os.path.join(SHOTS, r))],
              "rigtest_%s.png" % a, cols=3, title="RIG TEST // %s" % label)
    sheet(["lineup_all.png"], "lineup_cast.png", title="WARDEN CAST + KILLSHOT + SENTINEL")
    # officer details
    sheet(["id_officer_head.png", "id_officer_chip.png"], "officer_details.png", cols=2,
          title="ID OFFICER // CLEARANCE MARKER + ID CHIP")
    side_by_side("id_officer_chip.png", "chip.jpeg", "compare_chip.png",
                 "ID CHIP // MODELLED (LEFT) vs references/chip.jpeg (RIGHT)")
    # weapon sheet from isolated renders if present
    wp = [w for w in ("wpn_rifle.png", "wpn_heavy.png", "wpn_marksman.png")
          if os.path.exists(os.path.join(SHOTS, w))]
    if wp:
        sheet(wp, "weapons.png", cols=1, title="ENEMY WEAPONS // RIFLE / HEAVY / MARKSMAN")
