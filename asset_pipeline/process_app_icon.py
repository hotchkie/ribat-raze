#!/usr/bin/env python3
import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw
from collections import deque

SRC = "/home/box/agent-data/agents/40f79947-34c0-463d-aa0f-b04aceac4725/attachments/c6ef3eeb4f7bcee0e849f0d6c4afd9bcbc45f1543b741fdc911036c515911977.jpg"
OUT_DIR = "/workspace/ribat-raze/assets/ui"
os.makedirs(OUT_DIR, exist_ok=True)

img = Image.open(SRC).convert("RGB")
W, H = img.size
print(f"Loaded source icon: {W}x{H}")

arr = np.array(img, dtype=np.uint8)

# 1. Flood-fill from all 4 edges to find the black/very-dark rounded-square outer border
dark = (arr[:, :, 0].astype(int) + arr[:, :, 1].astype(int) + arr[:, :, 2].astype(int)) < 58
border_mask = np.zeros((H, W), dtype=bool)
q = deque()
for x in range(W):
    if dark[0, x]: border_mask[0, x] = True; q.append((0, x))
    if dark[H-1, x]: border_mask[H-1, x] = True; q.append((H-1, x))
for y in range(H):
    if dark[y, 0] and not border_mask[y, 0]: border_mask[y, 0] = True; q.append((y, 0))
    if dark[y, W-1] and not border_mask[y, W-1]: border_mask[y, W-1] = True; q.append((y, W-1))

while q:
    y, x = q.popleft()
    for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < H and 0 <= nx < W and not border_mask[ny, nx] and dark[ny, nx]:
            border_mask[ny, nx] = True
            q.append((ny, nx))

# Slightly dilate border_mask by 4px to catch dark anti-aliased fringe
mask_img = Image.fromarray((border_mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))
border_mask = np.array(mask_img) > 127

# Replace border_mask pixels by sampling radially inward toward the image center
cy, cx = H / 2.0, W / 2.0
cleaned = arr.copy()
ys, xs = np.where(border_mask)
for y, x in zip(ys, xs):
    vy, vx = cy - y, cx - x
    dist = max(1.0, (vy*vy + vx*vx) ** 0.5)
    uy, ux = vy / dist, vx / dist
    # Step inward until we hit non-border pixel (+3px further inside for clean color)
    sy, sx = y, x
    for step in range(1, int(dist)):
        ty = int(round(y + uy * step))
        tx = int(round(x + ux * step))
        if not border_mask[ty, tx]:
            sy = int(np.clip(round(y + uy * (step + 5)), 0, H - 1))
            sx = int(np.clip(round(x + ux * (step + 5)), 0, W - 1))
            break
    cleaned[y, x] = arr[sy, sx]

# Crop 2.5% inward so the edges are super clean full-bleed
pad = int(W * 0.025)
full_bleed = Image.fromarray(cleaned[pad:H-pad, pad:W-pad]).resize((1024, 1024), Image.LANCZOS)
full_bleed.save(os.path.join(OUT_DIR, "app_icon.png"))
full_bleed.resize((192, 192), Image.LANCZOS).save(os.path.join(OUT_DIR, "app_icon_192.png"))

# 2. Adaptive Background (1024x1024 & 432x432): warm sky-blue to desert-sand gradient matching artwork
bg = np.zeros((1024, 1024, 3), dtype=np.uint8)
for y in range(1024):
    t = y / 1023.0
    if t < 0.55:
        k = t / 0.55
        c = np.array([28, 128, 220]) * (1 - k) + np.array([150, 210, 245]) * k
    elif t < 0.68:
        k = (t - 0.55) / 0.13
        c = np.array([150, 210, 245]) * (1 - k) + np.array([218, 178, 118]) * k
    else:
        k = (t - 0.68) / 0.32
        c = np.array([218, 178, 118]) * (1 - k) + np.array([158, 106, 56]) * k
    bg[y, :] = c.astype(np.uint8)
bg_img = Image.fromarray(bg)
bg_img.save(os.path.join(OUT_DIR, "app_icon_adaptive_bg.png"))
bg_img.resize((432, 432), Image.LANCZOS).save(os.path.join(OUT_DIR, "app_icon_adaptive_bg_432.png"))

# 3. Adaptive Foreground (1024x1024 & 432x432):
# Scale full_bleed to 76% (778x778) centered on a transparent canvas with a soft feathered outer edge
# so it blends seamlessly over app_icon_adaptive_bg while keeping all characters + RIBAT RAZE inside the Android safe zone!
fg_canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
inner_size = 788
inner_art = full_bleed.resize((inner_size, inner_size), Image.LANCZOS).convert("RGBA")
# Create soft rounded-rect alpha feather around inner_art edge so transition to adaptive_bg is invisible
alpha = Image.new("L", (inner_size, inner_size), 0)
draw = ImageDraw.Draw(alpha)
draw.rounded_rectangle([16, 16, inner_size - 16, inner_size - 16], radius=96, fill=255)
alpha = alpha.filter(ImageFilter.GaussianBlur(14))
inner_art.putalpha(alpha)
offset = (1024 - inner_size) // 2
fg_canvas.paste(inner_art, (offset, offset), inner_art)
fg_canvas.save(os.path.join(OUT_DIR, "app_icon_adaptive_fg.png"))
fg_canvas.resize((432, 432), Image.LANCZOS).save(os.path.join(OUT_DIR, "app_icon_adaptive_fg_432.png"))

# 4. Extract crisp transparent "RIBAT RAZE" cracked-stone emblem logo from bottom half
# In the 1024x1024 source, the emblem spans roughly y=[575..985], x=[105..920]
y0, y1 = int(H * 0.56), int(H * 0.965)
x0, x1 = int(W * 0.095), int(W * 0.905)
crop = img.crop((x0, y0, x1, y1))
c_arr = np.array(crop, dtype=np.uint8)
cH, cW = c_arr.shape[:2]

# The emblem has a bold dark-navy outline (#0B1E3B) and bright orange outer rim (#D66510)
# Background outside the emblem is warm sandy desert / sky / dark icon border.
# Strategy: identify strong emblem pixels (dark navy outline OR bright saturated orange rim OR high-contrast cracked-stone lettering inside)
# Better & cleaner: flood-fill background from the outer border of the crop, stopping whenever we hit
# the dark navy border (brightness < 65 AND blue >= red) OR strong orange rim (R > 175, G in 65..140, B < 55)
r = c_arr[:, :, 0].astype(int)
g = c_arr[:, :, 1].astype(int)
b = c_arr[:, :, 2].astype(int)

is_navy = (r < 55) & (g < 75) & (b < 115) & ((b >= r - 5) | ((r + g + b) < 85))
is_orange = (r > 165) & (g > 55) & (g < 145) & (b < 55) & ((r - b) > 120)
# Exclude the bottom-left/right dark outer icon corners from stopping the flood fill!
# (Those are already captured by border_mask cropped to the same region)
crop_border_mask = border_mask[y0:y1, x0:x1]
wall = (is_navy | is_orange) & (~crop_border_mask)
# Also mark top-of-letters bright cream stone outline so flood fill doesn't leak into top of R/I/B/A/T
# Dilate wall by 2px so tiny 1px gaps never leak
wall_img = Image.fromarray((wall * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))
wall = np.array(wall_img) > 127

bg_mask = np.zeros((cH, cW), dtype=bool)
q2 = deque()
for x in range(cW):
    if not wall[0, x]: bg_mask[0, x] = True; q2.append((0, x))
    if not wall[cH-1, x]: bg_mask[cH-1, x] = True; q2.append((cH-1, x))
for y in range(cH):
    if not wall[y, 0] and not bg_mask[y, 0]: bg_mask[y, 0] = True; q2.append((y, 0))
    if not wall[y, cW-1] and not bg_mask[y, cW-1]: bg_mask[y, cW-1] = True; q2.append((y, cW-1))

while q2:
    y, x = q2.popleft()
    for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < cH and 0 <= nx < cW and not bg_mask[ny, nx] and not wall[ny, nx]:
            bg_mask[ny, nx] = True
            q2.append((ny, nx))

# Foreground alpha = not bg_mask (also remove crop_border_mask just in case)
fg_mask = (~bg_mask) & (~crop_border_mask)
alpha_arr = (fg_mask * 255).astype(np.uint8)
alpha_img = Image.fromarray(alpha_arr).filter(ImageFilter.GaussianBlur(1.0))

logo_rgba = crop.convert("RGBA")
logo_rgba.putalpha(alpha_img)
# Trim tight to non-transparent bounding box with 12px padding
bbox = logo_rgba.getbbox()
if bbox:
    logo_rgba = logo_rgba.crop(bbox)
    padded = Image.new("RGBA", (logo_rgba.width + 24, logo_rgba.height + 24), (0, 0, 0, 0))
    padded.paste(logo_rgba, (12, 12), logo_rgba)
    logo_rgba = padded

logo_rgba.save(os.path.join(OUT_DIR, "ribat_raze_logo.png"))
print(f"Saved app icons and logo ({logo_rgba.width}x{logo_rgba.height}) to {OUT_DIR}")
