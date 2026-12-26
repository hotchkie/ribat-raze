#!/usr/bin/env python3
import math
import os
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/workspace/ribat-raze/assets/ui"
os.makedirs(OUT_DIR, exist_ok=True)

OUTLINE = (28, 34, 48, 255)

def aa_canvas(w, h, scale=2):
    img = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img), scale

def finish(img, w, h, name):
    out = img.resize((w, h), Image.LANCZOS)
    path = os.path.join(OUT_DIR, name)
    out.save(path)
    print(f"Saved {name} ({w}x{h})")
    return out

def draw_rounded_rect(draw, box, r, fill, outline=None, width=0):
    draw.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)

# ============================================================================
# 1. SEAMLESS PARCHMENT DESERT MAP TILE (1080x1920)
# ============================================================================
def build_parchment_tile():
    W, H = 1080, 1920
    # Warm golden parchment gradient with subtle seamless vertical periodicity
    y = np.linspace(0, 2 * math.pi, H, endpoint=False)[:, None]
    x = np.linspace(0, 1, W)[None, :]
    wave = 0.5 + 0.5 * np.sin(y)
    # Base warm parchment #F5E0B4 <-> #EED299
    r = 246 - 9 * wave - 6 * np.abs(x - 0.5)
    g = 224 - 12 * wave - 8 * np.abs(x - 0.5)
    b = 176 - 16 * wave - 10 * np.abs(x - 0.5)
    # Subtle fine paper grain
    rng = np.random.default_rng(42)
    grain = rng.normal(0, 2.2, (H, W))
    arr = np.stack([
        np.clip(r + grain, 0, 255),
        np.clip(g + grain, 0, 255),
        np.clip(b + grain, 0, 255),
        np.full((H, W), 255)
    ], axis=-1).astype(np.uint8)
    img = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(img)

    # Subtle hand-drawn desert contour waves & ripple marks
    ripple_col = (218, 186, 130, 130)
    for rx, ry in [(150, 240), (830, 410), (220, 760), (900, 960), (140, 1320), (820, 1580), (480, 1790)]:
        for dy in (0, 16):
            pts = []
            for i in range(11):
                px = rx + i * 11
                py = ry + dy + math.sin(i * 1.1) * 5
                pts.append((px, py))
            d.line(pts, fill=ripple_col, width=4, joint="curve")

    # Faint compass rose watermark (upper-right & lower-left)
    def draw_compass(cx, cy, rad):
        col = (205, 170, 112, 115)
        d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], outline=col, width=4)
        d.ellipse([cx - rad*0.78, cy - rad*0.78, cx + rad*0.78, cy + rad*0.78], outline=col, width=2)
        for ang_deg in range(0, 360, 45):
            a = math.radians(ang_deg)
            ln = rad * (1.28 if ang_deg % 90 == 0 else 0.85)
            side = rad * (0.16 if ang_deg % 90 == 0 else 0.10)
            tip = (cx + math.cos(a) * ln, cy + math.sin(a) * ln)
            p1 = (cx + math.cos(a + math.pi/2) * side, cy + math.sin(a + math.pi/2) * side)
            p2 = (cx + math.cos(a - math.pi/2) * side, cy + math.sin(a - math.pi/2) * side)
            d.polygon([tip, p1, (cx, cy)], fill=col)
            d.polygon([tip, p2, (cx, cy)], outline=col)
    draw_compass(960, 140, 88)
    draw_compass(120, 1780, 74)

    # Hand-drawn sandstone mountain clusters (matching Base Demolish's charming map art!)
    def draw_mountains(mx, my, sc=1.0):
        # Soft shadow base
        d.ellipse([mx - 95*sc, my + 24*sc, mx + 95*sc, my + 58*sc], fill=(214, 180, 122, 145))
        peaks = [(-48, 34, -8, -32, 32, 34), (8, 38, 48, -12, 86, 38), (-82, 38, -56, 0, -26, 38)]
        for x1, y1, tx, ty, x2, y2 in peaks:
            poly_l = [(mx + x1*sc, my + y1*sc), (mx + tx*sc, my + ty*sc), (mx + (tx+4)*sc, my + y1*sc)]
            poly_r = [(mx + (tx+4)*sc, my + y1*sc), (mx + tx*sc, my + ty*sc), (mx + x2*sc, my + y2*sc)]
            d.polygon(poly_l, fill=(224, 188, 132, 235))
            d.polygon(poly_r, fill=(198, 158, 102, 235))
            d.line([poly_l[0], poly_l[1], poly_r[2]], fill=(162, 124, 74, 210), width=max(2, int(3*sc)))
            # Snow/sunlit cap highlight
            cap = [(mx + (tx - 10)*sc, my + (ty + 18)*sc), (mx + tx*sc, my + ty*sc), (mx + (tx + 10)*sc, my + (ty + 18)*sc)]
            d.polygon(cap, fill=(248, 232, 198, 200))

    draw_mountains(155, 510, 1.05)
    draw_mountains(910, 1440, 1.1)
    draw_mountains(165, 1180, 0.78)

    # Charming little palm-tree desert oases on the map margins
    def draw_palm(px, py, sc=1.0):
        d.ellipse([px - 58*sc, py + 24*sc, px + 58*sc, py + 62*sc], fill=(238, 208, 146, 210), outline=(196, 160, 104, 180), width=2)
        d.ellipse([px - 32*sc, py + 32*sc, px + 26*sc, py + 54*sc], fill=(128, 198, 194, 185))
        # Curved trunk
        trunk = [(px + 4*sc, py + 36*sc), (px + 12*sc, py + 2*sc), (px + 6*sc, py - 34*sc)]
        d.line(trunk, fill=(144, 102, 58, 235), width=max(4, int(10*sc)), joint="curve")
        # Fronds
        tx, ty = px + 6*sc, py - 36*sc
        for ang in (-155, -120, -60, -25, 15, 165):
            a = math.radians(ang)
            ex, ey = tx + math.cos(a)*46*sc, ty + math.sin(a)*28*sc + 10*sc
            mx2, my2 = tx + math.cos(a)*24*sc, ty + math.sin(a)*14*sc - 10*sc
            d.polygon([(tx, ty), (mx2, my2 - 6*sc), (ex, ey), (mx2, my2 + 7*sc)], fill=(124, 166, 86, 225), outline=(88, 122, 58, 200))

    draw_palm(925, 760, 0.95)
    draw_palm(135, 1560, 0.88)

    # Soft cream clouds floating near map margins
    def draw_cloud(cx, cy, sc=1.0):
        col = (252, 244, 224, 195)
        out = (212, 186, 142, 170)
        for ox, oy, rx, ry in [(-34, 6, 30, 22), (0, -8, 38, 28), (36, 6, 28, 20)]:
            d.ellipse([cx + (ox-rx)*sc, cy + (oy-ry)*sc, cx + (ox+rx)*sc, cy + (oy+ry)*sc], fill=col, outline=out, width=2)
        d.rectangle([cx - 38*sc, cy + 4*sc, cx + 38*sc, cy + 26*sc], fill=col)

    draw_cloud(910, 320, 1.15)
    draw_cloud(140, 880, 0.95)
    draw_cloud(890, 1180, 0.90)

    img.save(os.path.join(OUT_DIR, "map_parchment_tile.png"))
    print("Saved map_parchment_tile.png (1080x1920)")

# ============================================================================
# 2. MINI 3D-STYLED CAMPAIGN ISLANDS (280x200)
# ============================================================================
def build_island(name, top_col, rim_col, side_col, prop_kind):
    W, H = 280, 200
    img, d, S = aa_canvas(W, H, 2)
    cx, cy = 140*S, 124*S

    # Soft drop shadow underneath
    d.ellipse([cx - 116*S, cy + 16*S, cx + 116*S, cy + 62*S], fill=(120, 90, 48, 85))

    # Chunky 3D island cliff side (beveled oval + lobbed rocks)
    d.ellipse([cx - 108*S, cy - 12*S, cx + 108*S, cy + 52*S], fill=side_col, outline=OUTLINE, width=5*S)
    # Top plateau surface
    d.ellipse([cx - 106*S, cy - 30*S, cx + 106*S, cy + 32*S], fill=top_col, outline=OUTLINE, width=5*S)
    # Inner bright highlight rim
    d.ellipse([cx - 90*S, cy - 22*S, cx + 90*S, cy + 18*S], fill=rim_col)

    # Island-specific charming cartoon props
    if prop_kind == "desert":
        # Sandstone boulder + little green cactus
        d.pieslice([cx - 66*S, cy - 72*S, cx + 18*S, cy + 10*S], 180, 360, fill=(184, 134, 82, 255), outline=OUTLINE, width=4*S)
        d.pieslice([cx - 48*S, cy - 58*S, cx + 6*S, cy - 4*S], 200, 330, fill=(214, 166, 110, 255))
        # Cute cactus on right
        kx, ky = cx + 52*S, cy - 12*S
        draw_rounded_rect(d, [kx - 10*S, ky - 36*S, kx + 10*S, ky + 6*S], 10*S, (86, 174, 64, 255), OUTLINE, 4*S)
        draw_rounded_rect(d, [kx - 24*S, ky - 22*S, kx - 6*S, ky - 6*S], 6*S, (86, 174, 64, 255), OUTLINE, 3*S)
        draw_rounded_rect(d, [kx + 6*S, ky - 26*S, kx + 22*S, ky - 10*S], 6*S, (86, 174, 64, 255), OUTLINE, 3*S)
    elif prop_kind == "oasis":
        # Sparkling turquoise pond + palm tree
        d.ellipse([cx - 64*S, cy - 12*S, cx + 38*S, cy + 20*S], fill=(56, 198, 212, 255), outline=(34, 132, 150, 255), width=3*S)
        d.ellipse([cx - 44*S, cy - 6*S, cx + 8*S, cy + 6*S], fill=(142, 238, 246, 200))
        # Palm trunk + lush fronds
        px, py = cx + 48*S, cy - 4*S
        d.line([(px, py + 8*S), (px + 8*S, py - 24*S), (px + 2*S, py - 56*S)], fill=(146, 94, 48, 255), width=12*S, joint="curve")
        for ang in (-160, -110, -50, 0, 35):
            a = math.radians(ang)
            ex, ey = px + 2*S + math.cos(a)*40*S, py - 56*S + math.sin(a)*22*S + 10*S
            d.polygon([(px+2*S, py-56*S), (px+2*S + math.cos(a)*20*S, py-64*S + math.sin(a)*12*S), (ex, ey)], fill=(76, 178, 62, 255), outline=OUTLINE)
    elif prop_kind == "canyon":
        # Terracotta mudbrick mini-ribat turret!
        draw_rounded_rect(d, [cx - 46*S, cy - 66*S, cx + 24*S, cy + 4*S], 6*S, (206, 132, 82, 255), OUTLINE, 4*S)
        # Battlements
        for bx in (-44, -22, 0):
            draw_rounded_rect(d, [cx + bx*S, cy - 78*S, cx + (bx+16)*S, cy - 62*S], 3*S, (224, 154, 100, 255), OUTLINE, 3*S)
        # Dark arched doorway
        draw_rounded_rect(d, [cx - 22*S, cy - 30*S, cx + 0*S, cy + 4*S], 10*S, (58, 36, 26, 255), OUTLINE, 3*S)
    elif prop_kind == "boss":
        # Dark fortress keep + crimson skull banner!
        draw_rounded_rect(d, [cx - 56*S, cy - 78*S, cx + 44*S, cy + 6*S], 8*S, (98, 86, 82, 255), OUTLINE, 5*S)
        for bx in (-56, -28, 0, 26):
            draw_rounded_rect(d, [cx + bx*S, cy - 92*S, cx + (bx+20)*S, cy - 74*S], 4*S, (124, 108, 100, 255), OUTLINE, 4*S)
        # Crimson skull flag
        d.polygon([(cx - 18*S, cy - 58*S), (cx + 12*S, cy - 58*S), (cx + 12*S, cy - 16*S), (cx - 3*S, cy - 6*S), (cx - 18*S, cy - 16*S)], fill=(214, 42, 36, 255), outline=OUTLINE)
        d.ellipse([cx - 10*S, cy - 46*S, cx + 4*S, cy - 30*S], fill=(252, 246, 234, 255))
    elif prop_kind == "locked":
        # Cool gray stone boulder peaks
        d.polygon([(cx - 64*S, cy + 2*S), (cx - 22*S, cy - 62*S), (cx + 22*S, cy + 2*S)], fill=(142, 150, 162, 255), outline=OUTLINE)
        d.polygon([(cx - 10*S, cy + 6*S), (cx + 34*S, cy - 46*S), (cx + 68*S, cy + 6*S)], fill=(118, 126, 138, 255), outline=OUTLINE)
        d.line([(cx - 64*S, cy + 2*S), (cx - 22*S, cy - 62*S), (cx + 22*S, cy + 2*S)], fill=OUTLINE, width=4*S)

    finish(img, W, H, name)

# ============================================================================
# 3. CRISP TEARDROP MAP PINS (160x190)
# ============================================================================
def build_pin(name, pin_col, pin_hi, mode):
    W, H = 160, 190
    img, d, S = aa_canvas(W, H, 2)
    cx, cy = 80*S, 74*S
    rad = 58*S

    # Soft shadow at tip
    d.ellipse([cx - 24*S, 164*S, cx + 24*S, 182*S], fill=(40, 30, 18, 95))

    # Teardrop pin outer shape
    tip = (cx, 174*S)
    d.polygon([
        (cx - 48*S, cy + 24*S),
        (cx + 48*S, cy + 24*S),
        tip
    ], fill=pin_col, outline=OUTLINE)
    d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=pin_col, outline=OUTLINE, width=6*S)
    # Re-fill seamless triangle join & redraw crisp outer V edges
    d.polygon([(cx - 46*S, cy + 20*S), (cx + 46*S, cy + 20*S), (cx, 168*S)], fill=pin_col)
    d.line([(cx - 49*S, cy + 25*S), tip, (cx + 49*S, cy + 25*S)], fill=OUTLINE, width=6*S, joint="curve")

    # Glossy top highlight crescent
    d.arc([cx - rad + 8*S, cy - rad + 8*S, cx + rad - 8*S, cy + rad - 8*S], 200, 340, fill=pin_hi, width=6*S)

    # Inner crisp circular badge
    ir = 43*S
    inner_bg = (248, 250, 255, 255) if mode != "locked" else (222, 228, 236, 255)
    d.ellipse([cx - ir, cy - ir, cx + ir, cy + ir], fill=inner_bg, outline=OUTLINE, width=4*S)

    if mode in ("current", "completed"):
        # Stylized angry turbaned desert fighter portrait!
        # Dark shoulders
        d.pieslice([cx - 32*S, cy + 6*S, cx + 32*S, cy + 56*S], 180, 360, fill=(44, 48, 56, 255), outline=OUTLINE, width=3*S)
        # Warm face
        d.ellipse([cx - 21*S, cy - 18*S, cx + 21*S, cy + 20*S], fill=(214, 152, 108, 255), outline=OUTLINE, width=3*S)
        # Thick beard
        d.pieslice([cx - 21*S, cy - 4*S, cx + 21*S, cy + 24*S], 0, 180, fill=(42, 30, 24, 255), outline=OUTLINE, width=3*S)
        # Rich crimson/gold wrapped turban
        t_col = (212, 54, 42, 255) if mode == "current" else (52, 138, 86, 255)
        d.ellipse([cx - 26*S, cy - 36*S, cx + 26*S, cy - 4*S], fill=t_col, outline=OUTLINE, width=3*S)
        d.line([(cx - 22*S, cy - 16*S), (cx + 22*S, cy - 16*S)], fill=(36, 38, 44, 255), width=6*S)
        # Angry eyes + brows
        d.ellipse([cx - 12*S, cy - 8*S, cx - 4*S, cy - 1*S], fill=(255, 255, 255, 255), outline=OUTLINE, width=2*S)
        d.ellipse([cx + 4*S, cy - 8*S, cx + 12*S, cy - 1*S], fill=(255, 255, 255, 255), outline=OUTLINE, width=2*S)
        d.line([(cx - 14*S, cy - 11*S), (cx - 2*S, cy - 6*S)], fill=OUTLINE, width=3*S)
        d.line([(cx + 14*S, cy - 11*S), (cx + 2*S, cy - 6*S)], fill=OUTLINE, width=3*S)
    elif mode in ("boss_active", "boss_done"):
        # Bold stylized Boss Skull + Gold Crown/Turban emblem!
        d.ellipse([cx - 26*S, cy - 28*S, cx + 26*S, cy + 16*S], fill=(250, 244, 228, 255), outline=OUTLINE, width=4*S)
        draw_rounded_rect(d, [cx - 14*S, cy + 8*S, cx + 14*S, cy + 28*S], 6*S, (250, 244, 228, 255), OUTLINE, 4*S)
        d.ellipse([cx - 16*S, cy - 10*S, cx - 4*S, cy + 4*S], fill=OUTLINE)
        d.ellipse([cx + 4*S, cy - 10*S, cx + 16*S, cy + 4*S], fill=OUTLINE)
        # Gold crown band across top
        d.polygon([(cx-24*S, cy-18*S), (cx-18*S, cy-36*S), (cx-6*S, cy-24*S), (cx, cy-38*S), (cx+6*S, cy-24*S), (cx+18*S, cy-36*S), (cx+24*S, cy-18*S)], fill=(246, 192, 42, 255), outline=OUTLINE)
    elif mode == "locked":
        # Bold dark padlock icon
        d.arc([cx - 18*S, cy - 32*S, cx + 18*S, cy + 4*S], 180, 360, fill=(76, 86, 102, 255), width=8*S)
        draw_rounded_rect(d, [cx - 22*S, cy - 10*S, cx + 22*S, cy + 24*S], 8*S, (76, 86, 102, 255), OUTLINE, 4*S)
        d.ellipse([cx - 5*S, cy + 1*S, cx + 5*S, cy + 11*S], fill=(226, 232, 240, 255))

    # Glossy green checkmark overlay for completed & boss_done!
    if mode in ("completed", "boss_done"):
        pts = [(cx - 20*S, cy + 6*S), (cx - 4*S, cy + 22*S), (cx + 26*S, cy - 14*S)]
        d.line(pts, fill=OUTLINE, width=16*S, joint="curve")
        d.line(pts, fill=(56, 218, 48, 255), width=10*S, joint="curve")
        d.line([(cx - 18*S, cy + 4*S), (cx - 4*S, cy + 18*S), (cx + 24*S, cy - 16*S)], fill=(154, 248, 120, 255), width=3*S, joint="curve")

    finish(img, W, H, name)

# ============================================================================
# 4. 5 GLOSSY CARTOON BOTTOM-DOCK ICONS (192x192) + GOLD PLUS BUTTON (72x72)
# ============================================================================
def build_nav_home():
    # Ornate golden desert compass wheel (inspired by Base Demolish's ship wheel!)
    W = 192
    img, d, S = aa_canvas(W, W, 2)
    cx, cy = 96*S, 96*S
    # 8 wooden/golden spokes extending outward with rounded handles
    for i in range(8):
        a = math.radians(i * 45)
        x1, y1 = cx + math.cos(a)*26*S, cy + math.sin(a)*26*S
        x2, y2 = cx + math.cos(a)*76*S, cy + math.sin(a)*76*S
        d.line([(x1, y1), (x2, y2)], fill=OUTLINE, width=18*S)
        d.line([(x1, y1), (x2, y2)], fill=(224, 134, 34, 255), width=11*S)
        d.ellipse([x2-10*S, y2-10*S, x2+10*S, y2+10*S], fill=(246, 174, 54, 255), outline=OUTLINE, width=4*S)
    # Outer ring
    d.ellipse([cx - 60*S, cy - 60*S, cx + 60*S, cy + 60*S], fill=(214, 118, 28, 255), outline=OUTLINE, width=6*S)
    d.ellipse([cx - 42*S, cy - 42*S, cx + 42*S, cy + 42*S], fill=(0, 0, 0, 0), outline=OUTLINE, width=5*S)
    # Punch transparent center ring cleanly via alpha mask
    d.ellipse([cx - 39*S, cy - 39*S, cx + 39*S, cy + 39*S], fill=(0, 0, 0, 0))
    # Inner spokes visible inside ring
    for i in range(8):
        a = math.radians(i * 45)
        d.line([(cx, cy), (cx + math.cos(a)*40*S, cy + math.sin(a)*40*S)], fill=OUTLINE, width=12*S)
        d.line([(cx, cy), (cx + math.cos(a)*40*S, cy + math.sin(a)*40*S)], fill=(236, 152, 46, 255), width=6*S)
    # Bright gold center hub
    d.ellipse([cx - 24*S, cy - 24*S, cx + 24*S, cy + 24*S], fill=(250, 198, 52, 255), outline=OUTLINE, width=5*S)
    d.ellipse([cx - 12*S, cy - 12*S, cx + 12*S, cy + 12*S], fill=(255, 232, 134, 255), outline=OUTLINE, width=3*S)
    finish(img, W, W, "nav_home.png")

def build_nav_shop():
    # Glossy wooden & gold treasure chest (matching Base Demolish!)
    W = 192
    img, d, S = aa_canvas(W, W, 2)
    cx, cy = 96*S, 102*S
    # Rounded lid
    draw_rounded_rect(d, [cx - 66*S, cy - 58*S, cx + 66*S, cy + 4*S], 26*S, (196, 114, 42, 255), OUTLINE, 6*S)
    draw_rounded_rect(d, [cx - 56*S, cy - 48*S, cx + 56*S, cy - 22*S], 16*S, (232, 152, 68, 255))
    # Chest base
    draw_rounded_rect(d, [cx - 64*S, cy - 12*S, cx + 64*S, cy + 56*S], 16*S, (158, 86, 30, 255), OUTLINE, 6*S)
    # Gold vertical straps
    for sx in (-42, 24):
        draw_rounded_rect(d, [cx + sx*S, cy - 56*S, cx + (sx+18)*S, cy + 54*S], 5*S, (248, 196, 48, 255), OUTLINE, 4*S)
    # Gold horizontal seam
    draw_rounded_rect(d, [cx - 66*S, cy - 16*S, cx + 66*S, cy + 2*S], 4*S, (248, 196, 48, 255), OUTLINE, 4*S)
    # Ornate gold lock plate + keyhole
    draw_rounded_rect(d, [cx - 18*S, cy - 22*S, cx + 18*S, cy + 22*S], 10*S, (255, 214, 68, 255), OUTLINE, 5*S)
    d.ellipse([cx - 6*S, cy - 8*S, cx + 6*S, cy + 4*S], fill=OUTLINE)
    d.polygon([(cx - 4*S, cy + 2*S), (cx + 4*S, cy + 2*S), (cx + 6*S, cy + 14*S), (cx - 6*S, cy + 14*S)], fill=OUTLINE)
    finish(img, W, W, "nav_shop.png")

def build_nav_weapons():
    # Chunky glossy artillery shell angled 45 degrees with gold band & fiery tip!
    W = 192
    img, d, S = aa_canvas(W, W, 2)
    # Draw vertically on a subcanvas then rotate -35 deg
    sub = Image.new("RGBA", (W*S, W*S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sub)
    cx, cy = 96*S, 96*S
    # Fins
    sd.polygon([(cx-36*S, cy+54*S), (cx-16*S, cy+16*S), (cx+16*S, cy+16*S), (cx+36*S, cy+54*S)], fill=(196, 52, 38, 255), outline=OUTLINE)
    # Main steel casing
    draw_rounded_rect(sd, [cx - 24*S, cy - 36*S, cx + 24*S, cy + 44*S], 12*S, (86, 108, 128, 255), OUTLINE, 6*S)
    # Gloss highlight stripe
    draw_rounded_rect(sd, [cx - 14*S, cy - 28*S, cx - 4*S, cy + 34*S], 4*S, (148, 174, 198, 255))
    # Pointed red/orange warhead nose
    sd.polygon([(cx - 24*S, cy - 32*S), (cx, cy - 76*S), (cx + 24*S, cy - 32*S)], fill=(238, 72, 36, 255), outline=OUTLINE)
    sd.line([(cx - 24*S, cy - 32*S), (cx, cy - 76*S), (cx + 24*S, cy - 32*S)], fill=OUTLINE, width=6*S, joint="curve")
    # Bright gold collar band
    draw_rounded_rect(sd, [cx - 26*S, cy - 36*S, cx + 26*S, cy - 16*S], 6*S, (250, 198, 48, 255), OUTLINE, 5*S)
    rot = sub.rotate(-36, resample=Image.BICUBIC)
    img.alpha_composite(rot)
    finish(img, W, W, "nav_weapons.png")

def build_nav_upgrades():
    # Glossy emerald-and-gold upward upgrade arrow with star sparkle!
    W = 192
    img, d, S = aa_canvas(W, W, 2)
    cx, cy = 96*S, 98*S
    # Chunky upward chevron/arrow
    pts = [
        (cx, cy - 74*S),
        (cx + 66*S, cy - 4*S),
        (cx + 30*S, cy - 4*S),
        (cx + 30*S, cy + 66*S),
        (cx - 30*S, cy + 66*S),
        (cx - 30*S, cy - 4*S),
        (cx - 66*S, cy - 4*S),
    ]
    d.polygon(pts, fill=(56, 210, 52, 255), outline=OUTLINE)
    d.line(pts + [pts[0]], fill=OUTLINE, width=7*S, joint="curve")
    # Bright inner highlight
    hi = [(cx, cy - 58*S), (cx + 42*S, cy - 14*S), (cx + 16*S, cy - 14*S), (cx + 16*S, cy + 52*S), (cx - 16*S, cy + 52*S), (cx - 16*S, cy - 14*S), (cx - 42*S, cy - 14*S)]
    d.polygon(hi, fill=(116, 242, 92, 255))
    # Gold star badge on top-right
    sx, sy = cx + 44*S, cy - 48*S
    star = []
    for i in range(10):
        a = math.radians(i * 36 - 90)
        r = (26 if i % 2 == 0 else 12) * S
        star.append((sx + math.cos(a)*r, sy + math.sin(a)*r))
    d.polygon(star, fill=(255, 214, 54, 255), outline=OUTLINE)
    d.line(star + [star[0]], fill=OUTLINE, width=4*S, joint="curve")
    finish(img, W, W, "nav_upgrades.png")

def build_nav_wanted():
    # Glossy GWOT Most Wanted Ace of Spades playing card!
    W = 192
    img, d, S = aa_canvas(W, W, 2)
    sub = Image.new("RGBA", (W*S, W*S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sub)
    cx, cy = 96*S, 96*S
    # Back card peek
    draw_rounded_rect(sd, [cx - 42*S, cy - 64*S, cx + 56*S, cy + 68*S], 16*S, (232, 214, 178, 255), OUTLINE, 6*S)
    # Front cream card
    draw_rounded_rect(sd, [cx - 56*S, cy - 68*S, cx + 42*S, cy + 64*S], 16*S, (254, 248, 234, 255), OUTLINE, 6*S)
    # Gold inner frame
    draw_rounded_rect(sd, [cx - 46*S, cy - 58*S, cx + 32*S, cy + 54*S], 10*S, (254, 248, 234, 255), (218, 166, 44, 255), 4*S)
    # Bold crimson skull in center
    kx, ky = cx - 7*S, cy - 4*S
    sd.ellipse([kx - 22*S, ky - 24*S, kx + 22*S, ky + 16*S], fill=(212, 42, 36, 255), outline=OUTLINE, width=4*S)
    draw_rounded_rect(sd, [kx - 12*S, ky + 10*S, kx + 12*S, ky + 26*S], 5*S, (212, 42, 36, 255), OUTLINE, 4*S)
    sd.ellipse([kx - 13*S, ky - 8*S, kx - 3*S, ky + 4*S], fill=(254, 248, 234, 255))
    sd.ellipse([kx + 3*S, ky - 8*S, kx + 13*S, ky + 4*S], fill=(254, 248, 234, 255))
    rot = sub.rotate(-8, resample=Image.BICUBIC)
    img.alpha_composite(rot)
    finish(img, W, W, "nav_wanted.png")

def build_plus_button():
    W = 72
    img, d, S = aa_canvas(W, W, 2)
    draw_rounded_rect(d, [6*S, 6*S, 66*S, 66*S], 14*S, (248, 198, 34, 255), OUTLINE, 5*S)
    draw_rounded_rect(d, [12*S, 12*S, 60*S, 32*S], 8*S, (255, 232, 118, 200))
    # White plus with dark outline
    cx, cy = 36*S, 36*S
    draw_rounded_rect(d, [cx - 18*S, cy - 6*S, cx + 18*S, cy + 6*S], 4*S, (255, 255, 255, 255), OUTLINE, 3*S)
    draw_rounded_rect(d, [cx - 6*S, cy - 18*S, cx + 6*S, cy + 18*S], 4*S, (255, 255, 255, 255), OUTLINE, 3*S)
    draw_rounded_rect(d, [cx - 15*S, cy - 3*S, cx + 15*S, cy + 3*S], 2*S, (255, 255, 255, 255))
    finish(img, W, W, "btn_plus_gold.png")

build_parchment_tile()
build_island("island_desert.png", (236, 196, 118, 255), (248, 214, 142, 255), (186, 138, 72, 255), "desert")
build_island("island_oasis.png",  (154, 198, 92, 255),  (178, 218, 112, 255), (108, 144, 62, 255), "oasis")
build_island("island_canyon.png", (222, 152, 98, 255),  (238, 174, 118, 255), (168, 98, 56, 255),  "canyon")
build_island("island_boss.png",   (162, 128, 116, 255), (184, 146, 132, 255), (106, 78, 72, 255),  "boss")
build_island("island_locked.png", (166, 174, 184, 255), (188, 196, 206, 255), (114, 122, 134, 255),"locked")

build_pin("pin_completed.png",   (44, 166, 248, 255), (138, 218, 255, 255), "completed")
build_pin("pin_current.png",     (34, 152, 246, 255), (154, 224, 255, 255), "current")
build_pin("pin_boss_done.png",   (236, 168, 36, 255), (255, 226, 128, 255), "boss_done")
build_pin("pin_boss_active.png", (224, 54, 42, 255),  (255, 148, 124, 255), "boss_active")
build_pin("pin_locked.png",      (178, 186, 198, 255),(224, 230, 238, 255), "locked")

build_nav_home()
build_nav_shop()
build_nav_weapons()
build_nav_upgrades()
build_nav_wanted()
build_plus_button()
print("ALL 17 v0.6.0 UI ART ASSETS GENERATED!")
