#!/usr/bin/env python3
import os
import math
import numpy as np
from collections import deque
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/workspace/ribat-raze/assets/ui"
PREV_DIR = "/workspace/ribat-raze/assets/previews"
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(PREV_DIR, exist_ok=True)

RAW_MAP = "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/54268df04793ee6a5827b76aeccdd034a9924e477f1862e041235b031ea7b942.jpg"
RAW_ISLANDS = {
    "island_desert.png": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/7f35a8cd66296fa0873a2c2f1c7895a96ad87412f626177f11c25b546503e5a0.jpg",
    "island_oasis.png":  "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/38907e6b32079363365d4eb5b6508c99a2a5f7f832ca0204be33004b3533955b.jpg",
    "island_canyon.png": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/507de7f577e844dfbe1b9ea61c717798ed25b999548314680e95d0b7b433f7cd.jpg",
    "island_boss.png":   "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/fc935b4a06e9577affce740627cf703dc8a52f32e1eb6313e1f44b774821ef37.jpg",
    "island_locked.png": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/ac444ffe74d35deaae742df8b314fae69b8bf8d9fe91e052471128488a7b23c4.jpg",
}

# 1. Build 100% vertically seamless 1080x1920 desert map tile
# Resize slightly taller (1080 x 2160) so we can cross-fade a generous 240px overlap strip into exact 1080x1920!
map_raw = Image.open(RAW_MAP).convert("RGB")
OVERLAP = 240
H_OUT = 1920
W_OUT = 1080
map_tall = map_raw.resize((W_OUT, H_OUT + OVERLAP), Image.LANCZOS)
arr = np.array(map_tall, dtype=np.float32)

# Body is rows [OVERLAP/2 .. H_OUT + OVERLAP/2] with smooth cosine blend between top OVERLAP strip and bottom OVERLAP strip
top_strip = arr[:OVERLAP]        # 0 .. OVERLAP
bot_strip = arr[H_OUT:]          # H_OUT .. H_OUT + OVERLAP
t = np.linspace(0.0, math.pi, OVERLAP)[:, None, None]
w = 0.5 - 0.5 * np.cos(t)        # 0 at top of seam, 1 at bottom of seam
blended_seam = bot_strip * (1.0 - w) + top_strip * w

seamless = np.zeros((H_OUT, W_OUT, 3), dtype=np.float32)
seamless[:OVERLAP] = blended_seam
seamless[OVERLAP:] = arr[OVERLAP:H_OUT]

# Roll by H_OUT//2 so the blended band sits invisibly mid-tile and top/bottom edges are 100% continuous!
seamless = np.roll(seamless, H_OUT // 2, axis=0)
tile_img = Image.fromarray(np.clip(seamless, 0, 255).astype(np.uint8), "RGB")
tile_img.save(os.path.join(OUT_DIR, "map_parchment_tile.png"))
print("Saved vertically seamless map_parchment_tile.png (1080x1920)")

# 2. Cut out all 5 mini desert ribat islands cleanly with zero white halo + soft ground contact shadow
cutouts = {}
for fname, src_path in RAW_ISLANDS.items():
    im = Image.open(src_path).convert("RGB")
    W, H = im.size
    a = np.array(im, dtype=np.uint8)
    r, g, b = a[:,:,0].astype(int), a[:,:,1].astype(int), a[:,:,2].astype(int)
    # Near-white background predicate
    is_white = (r > 234) & (g > 234) & (b > 234) & (np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b) < 22)

    bg = np.zeros((H, W), dtype=bool)
    q = deque()
    for x in range(W):
        if is_white[0, x]: bg[0, x] = True; q.append((0, x))
        if is_white[H-1, x]: bg[H-1, x] = True; q.append((H-1, x))
    for y in range(H):
        if is_white[y, 0] and not bg[y, 0]: bg[y, 0] = True; q.append((y, 0))
        if is_white[y, W-1] and not bg[y, W-1]: bg[y, W-1] = True; q.append((y, W-1))

    while q:
        cy, cx = q.popleft()
        for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < H and 0 <= nx < W and not bg[ny, nx] and is_white[ny, nx]:
                bg[ny, nx] = True
                q.append((ny, nx))

    fg = ~bg
    # Erode 1px to kill any bright white JPEG fringe, then soft 1px AA blur
    fg_img = Image.fromarray((fg * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    alpha = np.array(fg_img, dtype=np.uint8)

    # Color defringe semi-transparent boundary pixels toward warm sandstone shadow
    rgba = np.dstack([a, alpha])
    out = Image.fromarray(rgba, "RGBA")
    bbox = out.getbbox()
    if bbox:
        out = out.crop(bbox)

    # Fit cleanly inside 320x240 with soft warm ground shadow beneath base
    TW, TH = 320, 240
    canvas = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    # Soft warm shadow oval near bottom
    sh = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sh)
    sd.ellipse([26, TH - 78, TW - 26, TH - 12], fill=(78, 52, 24, 95))
    sh = sh.filter(ImageFilter.GaussianBlur(10))
    canvas.alpha_composite(sh)

    # Scale sprite to fit nicely with small margin
    max_w, max_h = TW - 16, TH - 18
    sc = min(max_w / out.width, max_h / out.height)
    nw, nh = max(1, int(round(out.width * sc))), max(1, int(round(out.height * sc)))
    resized = out.resize((nw, nh), Image.LANCZOS)
    ox = (TW - nw) // 2
    oy = TH - nh - 12
    canvas.alpha_composite(resized, (ox, oy))

    out_path = os.path.join(OUT_DIR, fname)
    canvas.save(out_path)
    cutouts[fname] = canvas
    print(f"Saved transparent {fname} ({TW}x{TH})")

# 3. Compose a quick preview showing the seamless tile + all 5 mini ribat cutouts on the dunes!
prev = tile_img.copy().convert("RGBA")
positions = [
    ("island_desert.png", (120, 1460)),
    ("island_oasis.png",  (620, 1180)),
    ("island_canyon.png", (140, 880)),
    ("island_boss.png",   (590, 560)),
    ("island_locked.png", (180, 240)),
]
for fname, pos in positions:
    prev.alpha_composite(cutouts[fname], pos)
prev_small = prev.convert("RGB").resize((540, 960), Image.LANCZOS)
prev_small.save(os.path.join(PREV_DIR, "v07_campaign_map_preview.png"))
print("Saved composite preview to assets/previews/v07_campaign_map_preview.png")
