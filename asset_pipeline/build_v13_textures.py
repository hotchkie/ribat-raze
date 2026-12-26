#!/usr/bin/env python3
"""Generate rich 1024x1024 stylized painterly PBR textures (albedo, deep Sobel normal, roughness) for Ribat Raze v0.13.0."""
import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TEX_DIR = "/workspace/ribat-raze/assets/textures"
os.makedirs(TEX_DIR, exist_ok=True)
SIZE = 1024

def fbm_noise(size, octaves=(4, 8, 16, 32, 64), weights=(0.45, 0.25, 0.15, 0.10, 0.05), seed=42):
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    wsum = sum(weights)
    for freq, w in zip(octaves, weights):
        grid = rng.random((freq, freq)).astype(np.float32)
        img = Image.fromarray((grid * 255).astype(np.uint8), mode="L").resize((size, size), Image.BICUBIC)
        acc += (np.asarray(img, dtype=np.float32) / 255.0) * (w / wsum)
    return acc

def height_to_normal(height, strength=4.5):
    """Convert tileable float32 heightmap [0,1] into tangent-space RGB normal map."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= norm
    ny /= norm
    nz /= norm
    rgb = np.stack([
        np.clip((nx * 0.5 + 0.5) * 255, 0, 255),
        np.clip((ny * 0.5 + 0.5) * 255, 0, 255),
        np.clip((nz * 0.5 + 0.5) * 255, 0, 255),
    ], axis=-1).astype(np.uint8)
    return Image.fromarray(rgb, mode="RGB")

def save_pbr(prefix, albedo_rgb, height, rough_arr, normal_strength=5.0):
    Image.fromarray(np.clip(albedo_rgb, 0, 255).astype(np.uint8), mode="RGB").save(
        os.path.join(TEX_DIR, f"{prefix}_albedo.png")
    )
    height_to_normal(height, strength=normal_strength).save(
        os.path.join(TEX_DIR, f"{prefix}_normal.png")
    )
    Image.fromarray(np.clip(rough_arr * 255, 0, 255).astype(np.uint8), mode="L").save(
        os.path.join(TEX_DIR, f"{prefix}_roughness.png")
    )
    print(f"Saved {prefix} PBR maps")

# 1. MUDBRICK — Rich terracotta/ochre hand-laid desert mudbricks with chipped edges, mortar, and straw flecks
def make_mudbrick():
    rng = np.random.default_rng(101)
    n_fine = fbm_noise(SIZE, (8, 16, 32, 64, 128), (0.3, 0.25, 0.2, 0.15, 0.1), seed=11)
    n_warp = fbm_noise(SIZE, (4, 8, 16), (0.5, 0.3, 0.2), seed=12)

    albedo = np.zeros((SIZE, SIZE, 3), dtype=np.float32)
    height = np.zeros((SIZE, SIZE), dtype=np.float32)
    rough = np.full((SIZE, SIZE), 0.88, dtype=np.float32)

    # Dark warm mortar base
    mortar_col = np.array([105.0, 62.0, 32.0], dtype=np.float32)
    albedo[:, :] = mortar_col
    height[:, :] = 0.12

    rows = 8
    cols = 4
    row_h = SIZE // rows
    col_w = SIZE // cols
    mortar = 10

    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    # Organic edge wobble
    wob_x = ((n_warp - 0.5) * 9.0).astype(np.float32)
    wob_y = ((np.roll(n_warp, 128, axis=1) - 0.5) * 6.0).astype(np.float32)

    palette = [
        np.array([208, 132, 68], dtype=np.float32),
        np.array([196, 118, 56], dtype=np.float32),
        np.array([220, 146, 80], dtype=np.float32),
        np.array([182, 106, 48], dtype=np.float32),
        np.array([214, 138, 72], dtype=np.float32),
    ]

    for r in range(rows):
        offset = (col_w // 2) if (r % 2 == 1) else 0
        for c in range(-1, cols + 1):
            x0 = c * col_w + offset + mortar // 2
            x1 = (c + 1) * col_w + offset - mortar // 2
            y0 = r * row_h + mortar // 2
            y1 = (r + 1) * row_h - mortar // 2

            # Wrap-safe distance inside brick
            dx_l = (xx + wob_x) - x0
            dx_r = x1 - (xx + wob_x)
            dy_t = (yy + wob_y) - y0
            dy_b = y1 - (yy + wob_y)
            d_edge = np.minimum(np.minimum(dx_l, dx_r), np.minimum(dy_t, dy_b))

            mask = d_edge > 0
            if not np.any(mask):
                continue

            base_col = palette[(r * 7 + c * 3) % len(palette)] + rng.uniform(-10, 10, size=3)
            # Soft rounded bevel from mortar into brick face
            bevel = np.clip(d_edge / 14.0, 0.0, 1.0)
            bevel_smooth = bevel * bevel * (3.0 - 2.0 * bevel)

            # Subtle top-highlight & bottom-shadow for painterly depth
            vert_grad = np.clip((dy_t / max(1, y1 - y0)), 0.0, 1.0)
            shade = 1.08 - 0.16 * vert_grad

            b_h = 0.22 + 0.65 * bevel_smooth + (n_fine - 0.5) * 0.18
            b_col = base_col[None, None, :] * shade[:, :, None] * (0.86 + 0.28 * n_fine[:, :, None])
            # Slight dark rim near mortar
            rim = 0.72 + 0.28 * bevel_smooth
            b_col *= rim[:, :, None]

            albedo[mask] = b_col[mask]
            height[mask] = np.maximum(height[mask], b_h[mask])
            rough[mask] = 0.80 + (1.0 - bevel_smooth[mask]) * 0.14

    # Add subtle straw flecks & weathered pits
    pits = n_fine < 0.24
    albedo[pits] *= 0.85
    height[pits] -= 0.10
    save_pbr("mudbrick", albedo, np.clip(height, 0, 1), rough, normal_strength=6.5)

# 2. ADOBE — Warm hand-troweled sandy plaster with subtle weathered brick patches & cracks
def make_adobe():
    n1 = fbm_noise(SIZE, (4, 8, 16, 32, 64), (0.4, 0.25, 0.15, 0.12, 0.08), seed=21)
    n2 = fbm_noise(SIZE, (8, 16, 32, 64), (0.35, 0.3, 0.2, 0.15), seed=22)
    base = np.array([224.0, 166.0, 102.0], dtype=np.float32)
    warm = np.array([204.0, 134.0, 74.0], dtype=np.float32)

    albedo = base[None, None, :] * (0.84 + 0.30 * n1[:, :, None])
    # Subtle eroded terracotta patches showing through plaster
    patch = np.clip((n2 - 0.62) * 4.5, 0.0, 1.0)
    albedo = albedo * (1.0 - patch[:, :, None]) + warm[None, None, :] * patch[:, :, None]

    # Fine stucco grain + trowel ridges
    height = 0.55 + (n1 - 0.5) * 0.35 - patch * 0.22 + (n2 - 0.5) * 0.15
    rough = 0.84 + (1.0 - n1) * 0.12
    save_pbr("adobe", albedo, np.clip(height, 0, 1), rough, normal_strength=4.5)

# 3. WOOD — Rich hand-hewn dark walnut/timber with strong grain, plank seams & knots
def make_wood():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    n_grain = fbm_noise(SIZE, (4, 16, 64), (0.5, 0.3, 0.2), seed=31)
    # Elongated wood grain along X
    grain_wave = np.sin((yy * 0.14 + n_grain * 18.0)) * 0.5 + 0.5
    fine_grain = fbm_noise(SIZE, (16, 64, 128), (0.4, 0.35, 0.25), seed=32)

    dark_w = np.array([62.0, 36.0, 19.0], dtype=np.float32)
    mid_w  = np.array([104.0, 65.0, 36.0], dtype=np.float32)
    lite_w = np.array([132.0, 86.0, 48.0], dtype=np.float32)

    t = np.clip(grain_wave * 0.65 + fine_grain * 0.35, 0.0, 1.0)
    albedo = dark_w[None, None, :] * (1.0 - t[:, :, None]) + mid_w[None, None, :] * t[:, :, None]
    hi = np.clip((t - 0.68) * 3.0, 0.0, 1.0)
    albedo = albedo * (1.0 - hi[:, :, None]) + lite_w[None, None, :] * hi[:, :, None]

    height = 0.45 + 0.35 * t
    # 4 horizontal plank seams
    for py in range(0, SIZE, SIZE // 4):
        dist = np.minimum(np.abs(yy - py), SIZE - np.abs(yy - py))
        seam = np.clip(1.0 - dist / 6.0, 0.0, 1.0)
        albedo *= (1.0 - 0.55 * seam[:, :, None])
        height -= 0.38 * seam

    rough = 0.78 + (1.0 - t) * 0.15
    save_pbr("wood", albedo, np.clip(height, 0, 1), rough, normal_strength=5.5)

# 4. BANNER_SKULL — Crisp woven crimson banner with stylized ivory skull emblem
def make_banner_skull():
    n_cloth = fbm_noise(SIZE, (8, 32, 128), (0.35, 0.35, 0.3), seed=41)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    weave = (np.sin(xx * 0.9) * np.sin(yy * 0.9)) * 0.5 + 0.5

    crimson = np.array([186.0, 44.0, 38.0], dtype=np.float32)
    albedo = crimson[None, None, :] * (0.86 + 0.22 * n_cloth[:, :, None] + 0.06 * weave[:, :, None])

    # Dark stitched border
    border = (xx < 64) | (xx > SIZE - 64) | (yy < 64) | (yy > SIZE - 64)
    inner_b = ((xx >= 64) & (xx < 88)) | ((xx <= SIZE - 64) & (xx > SIZE - 88)) | ((yy >= 64) & (yy < 88)) | ((yy <= SIZE - 64) & (yy > SIZE - 88))
    albedo[border] *= 0.72
    albedo[inner_b] = np.array([218.0, 168.0, 92.0], dtype=np.float32) * 0.85

    img = Image.fromarray(np.clip(albedo, 0, 255).astype(np.uint8), mode="RGB")
    draw = ImageDraw.Draw(img)
    cx, cy = SIZE // 2, int(SIZE * 0.46)
    ivory = (244, 232, 206)
    outline = (78, 22, 18)

    # Cranium
    draw.ellipse([cx - 210, cy - 220, cx + 210, cy + 140], fill=ivory, outline=outline, width=16)
    # Cheekbones / Jaw
    draw.rounded_rectangle([cx - 125, cy + 40, cx + 125, cy + 235], radius=46, fill=ivory, outline=outline, width=16)
    # Blend cranium-jaw seam
    draw.ellipse([cx - 185, cy - 170, cx + 185, cy + 125], fill=ivory)
    # Eye sockets
    draw.ellipse([cx - 135, cy - 55, cx - 35, cy + 55], fill=outline)
    draw.ellipse([cx + 35, cy - 55, cx + 135, cy + 55], fill=outline)
    # Nose cavity
    draw.polygon([(cx, cy + 48), (cx - 32, cy + 115), (cx + 32, cy + 115)], fill=outline)
    # Teeth slots
    for tx in (-68, -22, 22, 68):
        draw.line([(cx + tx, cy + 150), (cx + tx, cy + 225)], fill=outline, width=14)

    albedo_final = np.asarray(img, dtype=np.float32)
    height = 0.50 + 0.14 * n_cloth + 0.08 * weave
    rough = np.full((SIZE, SIZE), 0.86, dtype=np.float32)
    save_pbr("banner_skull", albedo_final, height, rough, normal_strength=3.2)

# 5. DESERT_SAND — Golden wind-rippled desert sand
def make_desert_sand():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    n_med = fbm_noise(SIZE, (4, 8, 16), (0.5, 0.3, 0.2), seed=51)
    n_fine = fbm_noise(SIZE, (32, 64, 128), (0.4, 0.35, 0.25), seed=52)
    # Gentle S-curved wind ripples
    ripple = np.sin((yy * 0.065 + np.sin(xx * 0.012) * 3.5 + n_med * 5.0)) * 0.5 + 0.5
    ripple = np.power(ripple, 0.85)

    sand_hi = np.array([242.0, 198.0, 122.0], dtype=np.float32)
    sand_lo = np.array([208.0, 152.0, 82.0], dtype=np.float32)
    t = np.clip(ripple * 0.65 + n_fine * 0.35, 0.0, 1.0)
    albedo = sand_lo[None, None, :] * (1.0 - t[:, :, None]) + sand_hi[None, None, :] * t[:, :, None]
    height = 0.35 + 0.45 * ripple + 0.15 * n_fine
    rough = 0.88 + 0.08 * (1.0 - ripple)
    save_pbr("desert_sand", albedo, height, rough, normal_strength=2.6)

# 6. SANDSTONE_MESA — Stratified red-ochre/terracotta canyon cliff rock
def make_sandstone_mesa():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    n_warp = fbm_noise(SIZE, (4, 8, 16), (0.5, 0.3, 0.2), seed=61)
    n_rock = fbm_noise(SIZE, (8, 16, 32, 64), (0.35, 0.3, 0.2, 0.15), seed=62)
    strata = np.sin((yy * 0.055 + n_warp * 12.0)) * 0.5 + 0.5
    cracks = np.sin((xx * 0.035 + n_rock * 9.0)) * 0.5 + 0.5

    c_dark = np.array([154.0, 86.0, 48.0], dtype=np.float32)
    c_mid  = np.array([208.0, 130.0, 74.0], dtype=np.float32)
    c_lite = np.array([235.0, 168.0, 108.0], dtype=np.float32)

    t = np.clip(strata * 0.6 + n_rock * 0.4, 0.0, 1.0)
    albedo = c_dark[None, None, :] * (1.0 - t[:, :, None]) + c_mid[None, None, :] * t[:, :, None]
    hi = np.clip((t - 0.6) * 2.5, 0.0, 1.0)
    albedo = albedo * (1.0 - hi[:, :, None]) + c_lite[None, None, :] * hi[:, :, None]
    albedo *= (0.85 + 0.18 * cracks[:, :, None])

    height = 0.25 + 0.45 * strata + 0.20 * n_rock + 0.10 * cracks
    rough = 0.88 + 0.10 * (1.0 - strata)
    save_pbr("sandstone_mesa", albedo, np.clip(height, 0, 1), rough, normal_strength=6.0)

# 7. BURLAP — Woven tan burlap for plump sandbags
def make_burlap():
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    n_f = fbm_noise(SIZE, (8, 32, 64), (0.4, 0.35, 0.25), seed=71)
    weave_x = np.sin(xx * 0.55) * 0.5 + 0.5
    weave_y = np.sin(yy * 0.55) * 0.5 + 0.5
    weave = (weave_x + weave_y) * 0.5

    c1 = np.array([186.0, 148.0, 94.0], dtype=np.float32)
    c2 = np.array([222.0, 186.0, 128.0], dtype=np.float32)
    t = np.clip(weave * 0.55 + n_f * 0.45, 0.0, 1.0)
    albedo = c1[None, None, :] * (1.0 - t[:, :, None]) + c2[None, None, :] * t[:, :, None]
    height = 0.35 + 0.40 * weave + 0.20 * n_f
    rough = np.full((SIZE, SIZE), 0.92, dtype=np.float32)
    save_pbr("burlap", albedo, height, rough, normal_strength=4.2)

make_mudbrick()
make_adobe()
make_wood()
make_banner_skull()
make_desert_sand()
make_sandstone_mesa()
make_burlap()
print("All v0.13.0 high-res PBR textures generated successfully!")
