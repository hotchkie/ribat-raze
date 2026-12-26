#!/usr/bin/env python3
"""
Generate seamless 512x512 PBR texture sets (albedo, normal, roughness)
and crisp 256x256 transparent UI icons for Ribat Raze.
"""
import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TEX_DIR = "/workspace/ribat-raze/assets/textures"
UI_DIR = "/workspace/ribat-raze/assets/ui"
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(UI_DIR, exist_ok=True)

SIZE = 512

def tileable_noise(size, period, seed=0):
    rng = np.random.default_rng(seed)
    grid = rng.random((period, period), dtype=np.float32)
    y = np.linspace(0, period, size, endpoint=False)
    x = np.linspace(0, period, size, endpoint=False)
    yi = np.floor(y).astype(int) % period
    xi = np.floor(x).astype(int) % period
    yf = y - np.floor(y)
    xf = x - np.floor(x)
    # Smoothstep
    yf = yf * yf * (3 - 2 * yf)
    xf = xf * xf * (3 - 2 * xf)
    y1 = (yi + 1) % period
    x1 = (xi + 1) % period
    c00 = grid[np.ix_(yi, xi)]
    c10 = grid[np.ix_(yi, x1)]
    c01 = grid[np.ix_(y1, xi)]
    c11 = grid[np.ix_(y1, x1)]
    top = c00 * (1 - xf[None, :]) + c10 * xf[None, :]
    bot = c01 * (1 - xf[None, :]) + c11 * xf[None, :]
    return top * (1 - yf[:, None]) + bot * yf[:, None]

def fbm(size, octaves=((8, 0.5), (16, 0.25), (32, 0.15), (64, 0.1)), seed=0):
    out = np.zeros((size, size), dtype=np.float32)
    total = 0.0
    for i, (p, w) in enumerate(octaves):
        out += tileable_noise(size, p, seed=seed + i * 37) * w
        total += w
    return out / max(total, 1e-6)

def height_to_normal(height, strength=4.0):
    # Tileable Sobel gradient
    h = height.astype(np.float32)
    dx = (
        np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)
        + 0.5 * (np.roll(np.roll(h, -1, axis=1), -1, axis=0) - np.roll(np.roll(h, 1, axis=1), -1, axis=0))
        + 0.5 * (np.roll(np.roll(h, -1, axis=1), 1, axis=0) - np.roll(np.roll(h, 1, axis=1), 1, axis=0))
    ) * strength
    dy = (
        np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)
        + 0.5 * (np.roll(np.roll(h, -1, axis=0), -1, axis=1) - np.roll(np.roll(h, 1, axis=0), -1, axis=1))
        + 0.5 * (np.roll(np.roll(h, -1, axis=0), 1, axis=1) - np.roll(np.roll(h, 1, axis=0), 1, axis=1))
    ) * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(h)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= length
    ny /= length
    nz /= length
    rgb = np.stack([(nx * 0.5 + 0.5), (ny * 0.5 + 0.5), (nz * 0.5 + 0.5)], axis=-1)
    return (np.clip(rgb, 0, 1) * 255).astype(np.uint8)

def save_pbr(name, albedo_rgb, height, roughness, normal_strength=5.0):
    albedo_u8 = (np.clip(albedo_rgb, 0, 1) * 255).astype(np.uint8)
    normal_u8 = height_to_normal(height, strength=normal_strength)
    rough_u8 = (np.clip(roughness, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(albedo_u8, "RGB").save(os.path.join(TEX_DIR, f"{name}_albedo.png"))
    Image.fromarray(normal_u8, "RGB").save(os.path.join(TEX_DIR, f"{name}_normal.png"))
    Image.fromarray(rough_u8, "L").save(os.path.join(TEX_DIR, f"{name}_roughness.png"))
    print(f"Saved PBR set: {name}")

# 1. MUDBRICK (warm terracotta brick courses with mortar grooves & desert wear)
def make_mudbrick():
    rows = 8
    cols = 4
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    row_h = SIZE / rows
    col_w = SIZE / cols
    row_idx = np.floor(yy / row_h).astype(int)
    x_shift = (row_idx % 2) * (col_w * 0.5)
    xx_s = (xx + x_shift) % SIZE
    col_idx = np.floor(xx_s / col_w).astype(int)

    # Local coordinates within each brick [0, 1]
    ly = (yy % row_h) / row_h
    lx = (xx_s % col_w) / col_w

    # Warp edges slightly for hand-molded mudbrick look
    warp = (fbm(SIZE, ((8, 0.5), (16, 0.3), (32, 0.2)), seed=11) - 0.5) * 0.08
    mortar_y = np.minimum(ly + warp, 1.0 - ly - warp)
    mortar_x = np.minimum(lx + warp * 0.6, 1.0 - lx - warp * 0.6)
    edge_y = np.clip((mortar_y - 0.05) / 0.09, 0, 1)
    edge_x = np.clip((mortar_x - 0.03) / 0.06, 0, 1)
    brick_mask = edge_x * edge_y

    # Per-brick color variation
    rng = np.random.default_rng(101)
    brick_var = rng.uniform(-0.10, 0.10, size=(rows, cols))
    bvar = brick_var[row_idx % rows, col_idx % cols]

    grit = fbm(SIZE, ((16, 0.3), (32, 0.3), (64, 0.25), (128, 0.15)), seed=12)
    fine = tileable_noise(SIZE, 128, seed=13)

    # Base terracotta brick color (#C67642) & mortar (#7C4A2A)
    brick_col = np.array([0.78, 0.46, 0.26], dtype=np.float32)
    mortar_col = np.array([0.46, 0.29, 0.18], dtype=np.float32)
    albedo = mortar_col[None, None, :] * (1 - brick_mask[:, :, None]) + brick_col[None, None, :] * brick_mask[:, :, None]
    albedo += (bvar[:, :, None] * 0.8 + (grit[:, :, None] - 0.5) * 0.18 + (fine[:, :, None] - 0.5) * 0.06) * brick_mask[:, :, None]
    # Dust highlights in top crevices
    albedo += np.array([0.08, 0.06, 0.03])[None, None, :] * (1 - brick_mask[:, :, None]) * grit[:, :, None]

    height = brick_mask * 0.72 + grit * 0.22 + fine * 0.06
    roughness = 0.82 + (1 - brick_mask) * 0.14 + (grit - 0.5) * 0.10
    save_pbr("mudbrick", albedo, height, roughness, normal_strength=7.0)

# 2. ADOBE (sun-baked sandy plaster with cracks and subtle grit)
def make_adobe():
    base_n = fbm(SIZE, ((4, 0.35), (8, 0.3), (16, 0.2), (64, 0.15)), seed=21)
    fine_n = fbm(SIZE, ((32, 0.4), (64, 0.35), (128, 0.25)), seed=22)
    # Subtle ridged cracks
    ridge = 1.0 - np.abs(fbm(SIZE, ((6, 0.5), (12, 0.3), (24, 0.2)), seed=23) * 2.0 - 1.0)
    cracks = np.clip((ridge - 0.88) / 0.12, 0, 1) ** 2

    c_light = np.array([0.86, 0.66, 0.42], dtype=np.float32)
    c_dark = np.array([0.72, 0.50, 0.29], dtype=np.float32)
    albedo = c_dark[None, None, :] * (1 - base_n[:, :, None]) + c_light[None, None, :] * base_n[:, :, None]
    albedo += (fine_n[:, :, None] - 0.5) * 0.08
    albedo -= cracks[:, :, None] * np.array([0.22, 0.16, 0.10])[None, None, :]

    height = base_n * 0.4 + fine_n * 0.35 - cracks * 0.45 + 0.3
    roughness = 0.84 + (1 - fine_n) * 0.10 + cracks * 0.08
    save_pbr("adobe", albedo, height, roughness, normal_strength=4.5)

# 3. WOOD (dark weathered desert timber planks with wood grain)
def make_wood():
    planks = 6
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    plank_h = SIZE / planks
    p_idx = np.floor(yy / plank_h).astype(int)
    ly = (yy % plank_h) / plank_h

    # Plank seams
    seam = np.clip(np.minimum(ly, 1.0 - ly) / 0.045, 0, 1)
    # Stretched wood grain along X
    n_low = tileable_noise(SIZE, 8, seed=31)
    # Horizontal anisotropic grain
    rng = np.random.default_rng(32)
    y_grain = np.sin((yy / SIZE * 28.0 + n_low * 3.5) * math.pi * 2) * 0.5 + 0.5
    fine_grain = fbm(SIZE, ((16, 0.4), (64, 0.35), (128, 0.25)), seed=33)
    plank_tint = rng.uniform(-0.07, 0.07, size=planks)[p_idx % planks]

    c_dark = np.array([0.24, 0.14, 0.07], dtype=np.float32)
    c_mid = np.array([0.39, 0.24, 0.13], dtype=np.float32)
    grain_mix = y_grain * 0.55 + fine_grain * 0.45
    albedo = c_dark[None, None, :] * (1 - grain_mix[:, :, None]) + c_mid[None, None, :] * grain_mix[:, :, None]
    albedo += plank_tint[:, :, None]
    albedo *= (0.35 + 0.65 * seam[:, :, None])

    height = seam * 0.6 + grain_mix * 0.32 + fine_grain * 0.08
    roughness = 0.72 + (1 - grain_mix) * 0.18 + (1 - seam) * 0.12
    save_pbr("wood", albedo, height, roughness, normal_strength=6.0)

# 4. STONE (chiseled desert sandstone ashlar blocks)
def make_stone():
    rows = 4
    cols = 2
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    row_h = SIZE / rows
    col_w = SIZE / cols
    row_idx = np.floor(yy / row_h).astype(int)
    xx_s = (xx + (row_idx % 2) * (col_w * 0.5)) % SIZE
    col_idx = np.floor(xx_s / col_w).astype(int)
    ly = (yy % row_h) / row_h
    lx = (xx_s % col_w) / col_w

    warp = (fbm(SIZE, ((8, 0.6), (16, 0.4)), seed=41) - 0.5) * 0.04
    ey = np.clip((np.minimum(ly + warp, 1 - ly - warp) - 0.03) / 0.07, 0, 1)
    ex = np.clip((np.minimum(lx + warp, 1 - lx - warp) - 0.02) / 0.05, 0, 1)
    mask = ex * ey

    rng = np.random.default_rng(42)
    bvar = rng.uniform(-0.07, 0.07, size=(rows, cols))[row_idx % rows, col_idx % cols]
    grit = fbm(SIZE, ((8, 0.3), (16, 0.3), (32, 0.2), (64, 0.2)), seed=43)

    c_stone = np.array([0.66, 0.59, 0.48], dtype=np.float32)
    c_seam = np.array([0.38, 0.34, 0.28], dtype=np.float32)
    albedo = c_seam[None, None, :] * (1 - mask[:, :, None]) + c_stone[None, None, :] * mask[:, :, None]
    albedo += (bvar[:, :, None] + (grit[:, :, None] - 0.5) * 0.16) * mask[:, :, None]

    height = mask * 0.7 + grit * 0.3
    roughness = 0.78 + (1 - mask) * 0.15 + (grit - 0.5) * 0.12
    save_pbr("stone", albedo, height, roughness, normal_strength=6.5)

# 5. ARMOR METAL (riveted dark steel plates with metallic sheen)
def make_armor_metal():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    # 2x2 riveted steel panels
    half = SIZE // 2
    ly = (yy % half) / half
    lx = (xx % half) / half
    seam = np.clip(np.minimum(np.minimum(ly, 1 - ly), np.minimum(lx, 1 - lx)) / 0.028, 0, 1)
    bevel = np.clip(np.minimum(np.minimum(ly, 1 - ly), np.minimum(lx, 1 - lx)) / 0.075, 0, 1)

    # Rivets along panel margins
    rivets = np.zeros((SIZE, SIZE), dtype=np.float32)
    pts = [0.10, 0.30, 0.50, 0.70, 0.90]
    rivet_coords = []
    for p in pts:
        rivet_coords.extend([(p, 0.09), (p, 0.91), (0.09, p), (0.91, p)])
    for rx, ry in set(rivet_coords):
        d = np.sqrt((lx - rx) ** 2 + (ly - ry) ** 2)
        rivets = np.maximum(rivets, np.clip(1.0 - (d / 0.026) ** 2, 0, 1))

    brushed = fbm(SIZE, ((8, 0.3), (32, 0.35), (64, 0.35)), seed=51)
    scratches = fbm(SIZE, ((16, 0.5), (64, 0.5)), seed=52)

    c_steel = np.array([0.30, 0.34, 0.40], dtype=np.float32)
    c_seam = np.array([0.12, 0.14, 0.17], dtype=np.float32)
    c_rivet = np.array([0.46, 0.50, 0.56], dtype=np.float32)
    albedo = c_seam[None, None, :] * (1 - seam[:, :, None]) + c_steel[None, None, :] * seam[:, :, None]
    albedo += (brushed[:, :, None] - 0.5) * 0.09
    albedo = albedo * (1 - rivets[:, :, None] * 0.7) + c_rivet[None, None, :] * (rivets[:, :, None] * 0.7)

    height = seam * 0.35 + bevel * 0.25 + rivets * 0.35 + brushed * 0.05
    roughness = 0.34 + (1 - seam) * 0.35 + (scratches - 0.5) * 0.14 - rivets * 0.08
    save_pbr("armor_metal", albedo, height, roughness, normal_strength=7.0)

# 6. BUNKER CONCRETE (reinforced bunker concrete with form-tie bolts)
def make_bunker_concrete():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    half = SIZE // 2
    ly = (yy % half) / half
    lx = (xx % half) / half
    seam = np.clip(np.minimum(np.minimum(ly, 1 - ly), np.minimum(lx, 1 - lx)) / 0.02, 0, 1)

    n1 = fbm(SIZE, ((6, 0.35), (16, 0.3), (32, 0.2), (64, 0.15)), seed=61)
    pitting = np.clip((tileable_noise(SIZE, 64, seed=62) - 0.78) / 0.22, 0, 1)

    # Form-tie recessed bolt holes
    bolts = np.zeros((SIZE, SIZE), dtype=np.float32)
    for bx, by in [(0.18, 0.18), (0.82, 0.18), (0.18, 0.82), (0.82, 0.82)]:
        d = np.sqrt((lx - bx) ** 2 + (ly - by) ** 2)
        bolts = np.maximum(bolts, np.clip(1.0 - d / 0.045, 0, 1))

    c_conc = np.array([0.48, 0.49, 0.46], dtype=np.float32)
    c_dark = np.array([0.28, 0.29, 0.27], dtype=np.float32)
    albedo = c_dark[None, None, :] * (1 - seam[:, :, None]) + c_conc[None, None, :] * seam[:, :, None]
    albedo += (n1[:, :, None] - 0.5) * 0.14 - pitting[:, :, None] * 0.10 - bolts[:, :, None] * 0.16

    height = seam * 0.55 + n1 * 0.35 - pitting * 0.20 - bolts * 0.35 + 0.2
    roughness = 0.85 + (1 - n1) * 0.10 + pitting * 0.06
    save_pbr("bunker_concrete", albedo, height, roughness, normal_strength=6.0)

# 7. DESERT SAND (wind-rippled golden desert sand)
def make_desert_sand():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    warp = fbm(SIZE, ((4, 0.6), (8, 0.4)), seed=71) * 1.4
    ripples = np.sin((yy / SIZE * 10.0 + xx / SIZE * 2.0 + warp) * math.pi * 2) * 0.5 + 0.5
    ripples = ripples ** 1.3
    grain = tileable_noise(SIZE, 128, seed=72)

    c_light = np.array([0.93, 0.74, 0.38], dtype=np.float32)
    c_shad = np.array([0.80, 0.58, 0.27], dtype=np.float32)
    albedo = c_shad[None, None, :] * (1 - ripples[:, :, None]) + c_light[None, None, :] * ripples[:, :, None]
    albedo += (grain[:, :, None] - 0.5) * 0.05

    height = ripples * 0.75 + grain * 0.15 + warp * 0.10
    roughness = 0.80 + (1 - ripples) * 0.10 + (grain - 0.5) * 0.06
    save_pbr("desert_sand", albedo, height, roughness, normal_strength=3.5)

# 8. BANNER SKULL (crimson woven cloth with cream skull emblem)
def make_banner_skull():
    img = Image.new("RGB", (SIZE, SIZE), (172, 42, 36))
    draw = ImageDraw.Draw(img)
    # Dark gold/maroon border trim
    draw.rectangle([18, 18, SIZE - 18, SIZE - 18], outline=(112, 24, 20), width=14)
    draw.rectangle([34, 34, SIZE - 34, SIZE - 34], outline=(218, 174, 108), width=4)

    # Cream skull centered
    cx, cy = SIZE // 2, int(SIZE * 0.46)
    cream = (242, 224, 192)
    dark = (96, 22, 18)
    # Cranium
    draw.ellipse([cx - 98, cy - 108, cx + 98, cy + 58], fill=cream, outline=dark, width=6)
    # Cheekbones & jaw
    draw.rounded_rectangle([cx - 62, cy + 20, cx + 62, cy + 110], radius=22, fill=cream, outline=dark, width=6)
    # Blend cranium over jaw outline
    draw.ellipse([cx - 92, cy - 102, cx + 92, cy + 52], fill=cream)
    # Eye sockets
    draw.ellipse([cx - 64, cy - 38, cx - 16, cy + 16], fill=dark)
    draw.ellipse([cx + 16, cy - 38, cx + 64, cy + 16], fill=dark)
    # Nasal cavity
    draw.polygon([(cx, cy + 12), (cx - 16, cy + 46), (cx + 16, cy + 46)], fill=dark)
    # Teeth dividers
    for tx in [-32, -11, 11, 32]:
        draw.line([(cx + tx, cy + 68), (cx + tx, cy + 108)], fill=dark, width=6)

    arr = np.array(img, dtype=np.float32) / 255.0
    # Woven cloth weave + subtle grime
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    weave = (np.sin(xx * 0.7) * 0.5 + 0.5) * 0.5 + (np.sin(yy * 0.7) * 0.5 + 0.5) * 0.5
    grime = fbm(SIZE, ((8, 0.5), (16, 0.3), (32, 0.2)), seed=81)
    albedo = arr * (0.86 + 0.14 * grime[:, :, None] + (weave[:, :, None] - 0.5) * 0.05)
    height = weave * 0.35 + grime * 0.35
    roughness = 0.86 + (1 - weave) * 0.08
    save_pbr("banner_skull", albedo, height, roughness, normal_strength=2.5)


# === UI ICONS (256x256 transparent PNGs, rendered at 512x512 and downsampled for crisp AA) ===
def make_ui_icons():
    S = 512
    OUT = 256

    # 1. coin_dinar.png
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([28, 28, S - 28, S - 28], fill=(168, 106, 18, 255), outline=(92, 54, 8, 255), width=12)
    d.ellipse([44, 44, S - 44, S - 44], fill=(245, 194, 52, 255), outline=(255, 232, 128, 255), width=10)
    d.ellipse([80, 80, S - 80, S - 80], fill=(222, 160, 28, 255), outline=(176, 114, 16, 255), width=8)
    # Specular highlight arc
    d.arc([64, 64, S - 64, S - 64], 200, 320, fill=(255, 246, 188, 210), width=14)
    # Emblem: bold stylized "$" matching concept art #4
    cx, cy = S // 2, S // 2
    d.rectangle([cx - 12, cy - 118, cx + 12, cy + 118], fill=(138, 82, 10, 255))
    d.rectangle([cx - 8, cy - 114, cx + 8, cy + 114], fill=(255, 236, 140, 255))
    # S-curve using two thick arcs
    d.arc([cx - 70, cy - 92, cx + 70, cy + 12], 95, 345, fill=(138, 82, 10, 255), width=32)
    d.arc([cx - 70, cy - 12, cx + 70, cy + 92], 275, 165, fill=(138, 82, 10, 255), width=32)
    d.arc([cx - 66, cy - 88, cx + 66, cy + 8], 100, 340, fill=(255, 236, 140, 255), width=20)
    d.arc([cx - 66, cy - 8, cx + 66, cy + 88], 280, 160, fill=(255, 236, 140, 255), width=20)
    img.resize((OUT, OUT), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, "coin_dinar.png"))

    # 2. gem_aqeeq.png (faceted glowing purple gem)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = S // 2, S // 2
    outer = [(cx, 30), (420, 145), (420, 367), (cx, 482), (92, 367), (92, 145)]
    inner = [(cx, 106), (348, 185), (348, 327), (cx, 406), (164, 327), (164, 185)]
    d.polygon(outer, fill=(108, 34, 178, 255), outline=(58, 14, 102, 255), width=12)
    # Facets
    facet_cols = [
        (214, 134, 255, 255),
        (168, 76, 236, 255),
        (114, 34, 184, 255),
        (82, 20, 138, 255),
        (134, 52, 208, 255),
        (192, 104, 248, 255),
    ]
    for i in range(6):
        ni = (i + 1) % 6
        poly = [outer[i], outer[ni], inner[ni], inner[i]]
        d.polygon(poly, fill=facet_cols[i], outline=(76, 20, 128, 255), width=4)
    d.polygon(inner, fill=(176, 86, 244, 255), outline=(235, 185, 255, 255), width=6)
    # Gleam highlight
    d.polygon([(cx, 120), (320, 190), (cx, 230), (192, 190)], fill=(240, 206, 255, 165))
    img.resize((OUT, OUT), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, "gem_aqeeq.png"))

    # 3. rank_shield.png (gold & bronze rank crest shield with star)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    shield_out = [(256, 34), (434, 96), (416, 310), (256, 478), (96, 310), (78, 96)]
    shield_in = [(256, 68), (398, 120), (384, 294), (256, 434), (128, 294), (114, 120)]
    d.polygon(shield_out, fill=(232, 180, 56, 255), outline=(92, 58, 14, 255), width=12)
    d.polygon(shield_in, fill=(92, 62, 26, 255), outline=(255, 224, 124, 255), width=6)
    # 5-point gold star
    star = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = 104 if i % 2 == 0 else 46
        star.append((256 + math.cos(ang) * r, 245 + math.sin(ang) * r))
    d.polygon(star, fill=(255, 214, 72, 255), outline=(140, 86, 16, 255), width=8)
    img.resize((OUT, OUT), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, "rank_shield.png"))

    # 4. skull_icon.png (crimson stronghold health skull icon)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = 256, 230
    d.ellipse([cx - 165, cy - 165, cx + 165, cy + 125], fill=(214, 48, 38, 255), outline=(108, 18, 14, 255), width=14)
    d.rounded_rectangle([cx - 102, cy + 50, cx + 102, cy + 205], radius=34, fill=(214, 48, 38, 255), outline=(108, 18, 14, 255), width=14)
    d.ellipse([cx - 152, cy - 152, cx + 152, cy + 112], fill=(226, 56, 44, 255))
    # Eyes & nose
    d.ellipse([cx - 104, cy - 48, cx - 26, cy + 40], fill=(255, 242, 224, 255), outline=(108, 18, 14, 255), width=8)
    d.ellipse([cx + 26, cy - 48, cx + 104, cy + 40], fill=(255, 242, 224, 255), outline=(108, 18, 14, 255), width=8)
    d.polygon([(cx, cy + 32), (cx - 26, cy + 88), (cx + 26, cy + 88)], fill=(255, 242, 224, 255))
    for tx in [-46, 0, 46]:
        d.line([(cx + tx, cy + 132), (cx + tx, cy + 198)], fill=(108, 18, 14, 255), width=12)
    img.resize((OUT, OUT), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, "skull_icon.png"))

    # 5. armor_shield.png (steel-blue armored shield)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon(shield_out, fill=(198, 214, 230, 255), outline=(38, 56, 78, 255), width=12)
    d.polygon(shield_in, fill=(56, 108, 158, 255), outline=(232, 242, 252, 255), width=6)
    # Left half lighter metallic split
    half_left = [(256, 68), (256, 434), (128, 294), (114, 120)]
    d.polygon(half_left, fill=(84, 144, 198, 255))
    d.line([(256, 68), (256, 434)], fill=(220, 236, 250, 180), width=6)
    img.resize((OUT, OUT), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, "armor_shield.png"))

    # 6. heart_life.png (glossy crimson heart)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = []
    for i in range(120):
        t = i / 120.0 * math.pi * 2
        x = 16 * (math.sin(t) ** 3)
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((256 + x * 13.0, 246 + y * 13.0))
    d.polygon(pts, fill=(222, 42, 54, 255), outline=(112, 16, 24, 255), width=14)
    # Gloss highlight
    d.ellipse([128, 128, 210, 196], fill=(255, 146, 154, 180))
    img.resize((OUT, OUT), Image.Resampling.LANCZOS).save(os.path.join(UI_DIR, "heart_life.png"))
    print("Saved 6 UI icons in", UI_DIR)

if __name__ == "__main__":
    make_mudbrick()
    make_adobe()
    make_wood()
    make_stone()
    make_armor_metal()
    make_bunker_concrete()
    make_desert_sand()
    make_banner_skull()
    make_ui_icons()
