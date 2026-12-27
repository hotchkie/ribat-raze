#!/usr/bin/env python3
"""Regenerate Ribat Raid app-icon derivatives from assets/ui/app_icon.png.

The master icon already reads RIBAT RAID. This script does not rebuild the
master from the old RIBAT RAZE artwork, and it does not write ribat_raze_logo.png.
The in-game emblem is assets/ui/ribat_raid_logo.png.
"""
import os
import numpy as np
from PIL import Image, ImageFilter, ImageDraw

OUT_DIR = "/workspace/ribat-raze/assets/ui"
MASTER = os.path.join(OUT_DIR, "app_icon.png")

full_bleed = Image.open(MASTER).convert("RGB")
if full_bleed.size != (1024, 1024):
    full_bleed = full_bleed.resize((1024, 1024), Image.LANCZOS)
full_bleed.save(os.path.join(OUT_DIR, "app_icon.png"))
full_bleed.resize((192, 192), Image.LANCZOS).save(os.path.join(OUT_DIR, "app_icon_192.png"))

# Adaptive background: warm sky-blue to desert-sand gradient matching the artwork.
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

# Adaptive foreground: artwork at 788px, centered, with a soft feathered edge
# so characters and the RIBAT RAID emblem stay inside the Android safe zone.
inner_size = 788
fg_canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
inner_art = full_bleed.resize((inner_size, inner_size), Image.LANCZOS).convert("RGBA")
alpha = Image.new("L", (inner_size, inner_size), 0)
draw = ImageDraw.Draw(alpha)
draw.rounded_rectangle([16, 16, inner_size - 16, inner_size - 16], radius=96, fill=255)
alpha = alpha.filter(ImageFilter.GaussianBlur(14))
inner_art.putalpha(alpha)
offset = (1024 - inner_size) // 2
fg_canvas.paste(inner_art, (offset, offset), inner_art)
fg_canvas.save(os.path.join(OUT_DIR, "app_icon_adaptive_fg.png"))
fg_canvas.resize((432, 432), Image.LANCZOS).save(os.path.join(OUT_DIR, "app_icon_adaptive_fg_432.png"))

print(f"Regenerated Ribat Raid icon derivatives from {MASTER}")
