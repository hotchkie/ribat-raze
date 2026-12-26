import os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TEX_DIR = "/workspace/ribat-raze/assets/textures"
os.makedirs(TEX_DIR, exist_ok=True)
S = 512

def save_pbr(name, albedo_rgb, height_f, rough_f):
    Image.fromarray(np.clip(albedo_rgb, 0, 255).astype(np.uint8), "RGB").save(os.path.join(TEX_DIR, f"{name}_albedo.png"), optimize=True)
    # Normal map from height_f (0..1)
    gx = np.roll(height_f, -1, axis=1) - np.roll(height_f, 1, axis=1)
    gy = np.roll(height_f, -1, axis=0) - np.roll(height_f, 1, axis=0)
    nz = np.ones_like(height_f) * 0.35
    nx = -gx * 2.2
    ny = -gy * 2.2
    norm = np.sqrt(nx*nx + ny*ny + nz*nz) + 1e-6
    n_rgb = np.stack([(nx/norm)*0.5+0.5, (ny/norm)*0.5+0.5, (nz/norm)*0.5+0.5], axis=-1) * 255.0
    Image.fromarray(np.clip(n_rgb, 0, 255).astype(np.uint8), "RGB").save(os.path.join(TEX_DIR, f"{name}_normal.png"), optimize=True)
    Image.fromarray(np.clip(rough_f * 255.0, 0, 255).astype(np.uint8), "L").save(os.path.join(TEX_DIR, f"{name}_roughness.png"), optimize=True)

rng = np.random.default_rng(42)

# --- 1. MUD BRICK (#C67B43 warm terracotta with deep mortar grooves & sunlit bevels) ---
h = np.ones((S, S), dtype=np.float32) * 0.85
col = np.zeros((S, S, 3), dtype=np.float32)
base = np.array([198.0, 123.0, 67.0]) # #C67B43
rows = 8
rh = S // rows
cols = 4
cw = S // cols
for r in range(rows):
    y0, y1 = r * rh, (r + 1) * rh
    shift = (cw // 2) if (r % 2 == 1) else 0
    for c in range(-1, cols + 1):
        x0 = c * cw + shift
        x1 = x0 + cw
        tint = rng.uniform(-16.0, 16.0)
        warm = rng.uniform(-6.0, 8.0)
        bcol = base + np.array([tint + warm, tint * 0.72, tint * 0.45])
        xs = max(0, x0); xe = min(S, x1)
        if xs < xe:
            col[y0:y1, xs:xe] = bcol
            # Top sunlit bevel, bottom shadow
            col[y0+3:min(y0+8, y1), xs:xe] += 18.0
            col[max(y0, y1-7):y1-2, xs:xe] -= 22.0
            # Mortar grooves
            h[y0:y0+4, xs:xe] = 0.15
            h[y1-3:y1, xs:xe] = 0.15
            if x0 >= 0 and x0 < S:
                h[y0:y1, x0:min(S, x0+4)] = 0.15
            if x1-3 >= 0 and x1-3 < S:
                h[y0:y1, max(0, x1-3):min(S, x1)] = 0.15

# Grain + weathered pockmarks
noise = rng.normal(0, 8.5, (S, S, 1))
col += noise
mortar_mask = (h < 0.3)
col[mortar_mask] = np.array([108.0, 64.0, 34.0]) + rng.normal(0, 5.0, (mortar_mask.sum(), 3))
rough = np.where(mortar_mask, 0.96, 0.84) + rng.uniform(-0.04, 0.04, (S, S))
save_pbr("mudbrick", col, h, rough)

# --- 2. ADOBE (#DDA059 sun-baked golden plaster) ---
ad_base = np.array([221.0, 160.0, 89.0]) # #DDA059
yy, xx = np.mgrid[0:S, 0:S]
wave = (np.sin(xx * 0.045) * np.cos(yy * 0.038) + np.sin((xx + yy) * 0.025)) * 0.5
ad_h = 0.65 + wave * 0.14 + rng.normal(0, 0.04, (S, S))
ad_col = ad_base[None, None, :] + wave[:, :, None] * 14.0 + rng.normal(0, 6.0, (S, S, 3))
ad_rough = np.clip(0.86 + rng.normal(0, 0.04, (S, S)), 0.72, 0.98)
save_pbr("adobe", ad_col, ad_h, ad_rough)

# --- 3. WOOD (#5C3B1E / #6E4725 rich rustic dark timber planks) ---
w_base = np.array([104.0, 66.0, 34.0])
w_col = np.zeros((S, S, 3), dtype=np.float32)
w_h = np.ones((S, S), dtype=np.float32) * 0.75
planks = 6
ph = S // planks
for p in range(planks):
    y0, y1 = p * ph, (p + 1) * ph
    ptint = rng.uniform(-12, 12)
    grain = np.sin(yy[y0:y1, :] * 0.35 + np.sin(xx[y0:y1, :] * 0.025) * 4.5) * 11.0
    w_col[y0:y1, :] = w_base + ptint + grain[:, :, None] * np.array([1.0, 0.7, 0.45])
    w_h[y0:y0+4, :] = 0.15
    w_col[y0:y0+4, :] = np.array([46.0, 28.0, 14.0])
w_col += rng.normal(0, 4.5, (S, S, 3))
w_rough = np.clip(0.82 + rng.normal(0, 0.05, (S, S)), 0.68, 0.96)
save_pbr("wood", w_col, w_h, w_rough)

# --- 4. DESERT SAND (#E8BE62 warm golden sand ripples) ---
s_base = np.array([232.0, 190.0, 98.0]) # #E8BE62
rip = np.sin(yy * 0.09 + np.sin(xx * 0.02) * 2.2)
s_h = 0.55 + rip * 0.18 + rng.normal(0, 0.03, (S, S))
s_col = s_base[None, None, :] + rip[:, :, None] * 12.0 + rng.normal(0, 5.0, (S, S, 3))
s_rough = np.clip(0.90 + rng.normal(0, 0.03, (S, S)), 0.78, 0.98)
save_pbr("desert_sand", s_col, s_h, s_rough)

# --- 5. CRIMSON SKULL BANNER (#B62A24 + bold cream skull emblem) ---
ban = Image.new("RGB", (S, S), (182, 42, 36)) # #B62A24
dr = ImageDraw.Draw(ban)
# Gold/dark-red border stripe
dr.rectangle([20, 20, S-20, S-20], outline=(120, 24, 20), width=12)
dr.rectangle([38, 38, S-38, S-38], outline=(235, 198, 120), width=5)
# Bold stylized cream skull in center
cream = (242, 224, 184)
dark = (68, 16, 14)
dr.ellipse([136, 108, 376, 326], fill=cream, outline=dark, width=8)
dr.rounded_rectangle([186, 280, 326, 396], radius=24, fill=cream, outline=dark, width=8)
# Eye sockets
dr.ellipse([176, 196, 238, 260], fill=dark)
dr.ellipse([274, 196, 336, 260], fill=dark)
# Nose cavity
dr.polygon([(256, 258), (236, 298), (276, 298)], fill=dark)
# Teeth notches
for tx in (216, 242, 268, 294):
    dr.rectangle([tx-4, 344, tx+4, 394], fill=dark)
ban_arr = np.array(ban).astype(np.float32) + rng.normal(0, 4.0, (S, S, 3))
bh = np.ones((S, S), dtype=np.float32) * 0.6 + np.sin(xx * 0.08) * 0.05
save_pbr("banner_skull", ban_arr, bh, np.ones((S, S), dtype=np.float32) * 0.88)

print("Upgraded 5 concept-art PBR texture sets!")
