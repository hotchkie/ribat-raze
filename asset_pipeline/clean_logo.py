#!/usr/bin/env python3
import numpy as np
from PIL import Image, ImageFilter
from collections import deque

p = "/workspace/ribat-raze/assets/ui/ribat_raze_logo.png"
img = Image.open(p).convert("RGBA")
arr = np.array(img)
H, W = arr.shape[:2]

# Binary mask of solid pixels
mask = arr[:, :, 3] > 140
# Morphological opening (erode 3px then dilate 3px) to detach tiny top speckles from the main shield
m_img = Image.fromarray((mask * 255).astype(np.uint8))
m_eroded = np.array(m_img.filter(ImageFilter.MinFilter(7))) > 127

# Keep only the largest connected component (the main RIBAT RAZE shield)
visited = np.zeros((H, W), dtype=bool)
best_comp = []
for y in range(0, H, 2):
    for x in range(0, W, 2):
        if m_eroded[y, x] and not visited[y, x]:
            comp = []
            q = deque([(y, x)])
            visited[y, x] = True
            while q:
                cy, cx = q.popleft()
                comp.append((cy, cx))
                for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < H and 0 <= nx < W and not visited[ny, nx] and m_eroded[ny, nx]:
                        visited[ny, nx] = True
                        q.append((ny, nx))
            if len(comp) > len(best_comp):
                best_comp = comp

clean = np.zeros((H, W), dtype=np.uint8)
for y, x in best_comp:
    clean[y, x] = 255
# Dilate back 3px and intersect with original alpha for crisp anti-aliased edge
clean_img = Image.fromarray(clean).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(1.0))
new_alpha = np.minimum(arr[:, :, 3], np.array(clean_img))
arr[:, :, 3] = new_alpha

out = Image.fromarray(arr)
bbox = out.getbbox()
if bbox:
    out = out.crop(bbox)
    padded = Image.new("RGBA", (out.width + 16, out.height + 16), (0, 0, 0, 0))
    padded.paste(out, (8, 8), out)
    out = padded
out.save(p)
print("Cleaned logo:", out.size)
