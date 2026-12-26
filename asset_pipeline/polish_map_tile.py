#!/usr/bin/env python3
import math, os
import numpy as np
from PIL import Image, ImageDraw

OUT_DIR = "/workspace/ribat-raze/assets/ui"
W, H = 1080, 1920
y = np.linspace(0, 2 * math.pi, H, endpoint=False)[:, None]
x = np.linspace(0, 1, W)[None, :]
wave = 0.5 + 0.5 * np.sin(y)
r = 248 - 8 * wave - 5 * np.abs(x - 0.5)
g = 226 - 11 * wave - 7 * np.abs(x - 0.5)
b = 178 - 14 * wave - 9 * np.abs(x - 0.5)
rng = np.random.default_rng(42)
grain = rng.normal(0, 1.8, (H, W))
arr = np.stack([
    np.clip(r + grain, 0, 255),
    np.clip(g + grain, 0, 255),
    np.clip(b + grain, 0, 255),
    np.full((H, W), 255)
], axis=-1).astype(np.uint8)
base = Image.fromarray(arr, "RGBA")

ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(ov)

# Soft contour waves
ripple_col = (204, 168, 108, 110)
for rx, ry in [(150, 240), (830, 410), (220, 760), (900, 960), (140, 1320), (820, 1580), (480, 1790)]:
    for dy in (0, 16):
        pts = [(rx + i * 11, ry + dy + math.sin(i * 1.1) * 5) for i in range(11)]
        d.line(pts, fill=ripple_col, width=4, joint="curve")

# Faint warm compass rose watermark
def draw_compass(cx, cy, rad):
    col = (196, 158, 98, 95)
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
draw_compass(970, 130, 92)
draw_compass(115, 1790, 78)

# Soft hand-drawn desert mountains
def draw_mountains(mx, my, sc=1.0):
    d.ellipse([mx - 95*sc, my + 24*sc, mx + 95*sc, my + 58*sc], fill=(214, 178, 118, 130))
    peaks = [(-48, 34, -8, -32, 32, 34), (8, 38, 48, -12, 86, 38), (-82, 38, -56, 0, -26, 38)]
    for x1, y1, tx, ty, x2, y2 in peaks:
        poly_l = [(mx + x1*sc, my + y1*sc), (mx + tx*sc, my + ty*sc), (mx + (tx+4)*sc, my + y1*sc)]
        poly_r = [(mx + (tx+4)*sc, my + y1*sc), (mx + tx*sc, my + ty*sc), (mx + x2*sc, my + y2*sc)]
        d.polygon(poly_l, fill=(226, 190, 134, 215))
        d.polygon(poly_r, fill=(202, 162, 106, 215))
        d.line([poly_l[0], poly_l[1], poly_r[2]], fill=(168, 128, 76, 180), width=max(2, int(3*sc)))
        cap = [(mx + (tx - 10)*sc, my + (ty + 18)*sc), (mx + tx*sc, my + ty*sc), (mx + (tx + 10)*sc, my + (ty + 18)*sc)]
        d.polygon(cap, fill=(252, 240, 212, 185))
draw_mountains(155, 510, 1.05)
draw_mountains(910, 1440, 1.1)
draw_mountains(165, 1180, 0.78)

# Palm oases
def draw_palm(px, py, sc=1.0):
    d.ellipse([px - 58*sc, py + 24*sc, px + 58*sc, py + 62*sc], fill=(238, 208, 146, 190), outline=(196, 160, 104, 150), width=2)
    d.ellipse([px - 32*sc, py + 32*sc, px + 26*sc, py + 54*sc], fill=(122, 196, 192, 165))
    d.line([(px + 4*sc, py + 36*sc), (px + 12*sc, py + 2*sc), (px + 6*sc, py - 34*sc)], fill=(154, 112, 66, 210), width=max(4, int(10*sc)), joint="curve")
    tx, ty = px + 6*sc, py - 36*sc
    for ang in (-155, -120, -60, -25, 15, 165):
        a = math.radians(ang)
        ex, ey = tx + math.cos(a)*46*sc, ty + math.sin(a)*28*sc + 10*sc
        mx2, my2 = tx + math.cos(a)*24*sc, ty + math.sin(a)*14*sc - 10*sc
        d.polygon([(tx, ty), (mx2, my2 - 6*sc), (ex, ey), (mx2, my2 + 7*sc)], fill=(130, 170, 92, 200), outline=(96, 130, 66, 165))
draw_palm(925, 760, 0.95)
draw_palm(135, 1560, 0.88)

# Warm sunlit cream clouds (alpha-composited!)
def draw_cloud(cx, cy, sc=1.0):
    col = (255, 248, 232, 215)
    out = (212, 184, 136, 150)
    for ox, oy, rx, ry in [(-34, 6, 30, 22), (0, -8, 38, 28), (36, 6, 28, 20)]:
        d.ellipse([cx + (ox-rx)*sc, cy + (oy-ry)*sc, cx + (ox+rx)*sc, cy + (oy+ry)*sc], fill=col, outline=out, width=2)
    d.rectangle([cx - 38*sc, cy + 4*sc, cx + 38*sc, cy + 25*sc], fill=col)
draw_cloud(910, 320, 1.15)
draw_cloud(140, 880, 0.95)
draw_cloud(890, 1180, 0.90)

final = Image.alpha_composite(base, ov).convert("RGB")
final.save(os.path.join(OUT_DIR, "map_parchment_tile.png"))
print("Polished map_parchment_tile.png!")
