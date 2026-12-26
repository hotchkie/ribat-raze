
from PIL import Image
import numpy as np
from collections import deque

src = "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/a3a9248d216d4207ff3658282feecce752d2c1566fb7a6e30993503f6c2d99fd.jpg"
dst = "/workspace/ribat-raze/assets/ui/ribat_raid_logo.png"

im = Image.open(src).convert("RGBA")
arr = np.array(im, dtype=np.uint8)
h, w, _ = arr.shape

# Flood-fill from all 4 edges for near-black background pixels
rgb = arr[:, :, :3].astype(np.int16)
lum = rgb.max(axis=2)
bg = np.zeros((h, w), dtype=bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if lum[y, x] < 24 and not bg[y, x]:
            bg[y, x] = True
            q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if lum[y, x] < 24 and not bg[y, x]:
            bg[y, x] = True
            q.append((y, x))

while q:
    cy, cx = q.popleft()
    for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
        ny, nx = cy + dy, cx + dx
        if 0 <= ny < h and 0 <= nx < w and not bg[ny, nx] and lum[ny, nx] < 22:
            bg[ny, nx] = True
            q.append((ny, nx))

# Soft anti-aliased alpha edge on 1px boundary next to bg
alpha = np.where(bg, 0, 255).astype(np.uint8)
# Feather pixels adjacent to bg that are dark
from PIL import ImageFilter
bg_img = Image.fromarray(np.where(bg, 255, 0).astype(np.uint8))
dilated = np.array(bg_img.filter(ImageFilter.MaxFilter(3))) > 128
edge = dilated & (~bg) & (lum < 45)
alpha[edge] = np.clip((lum[edge].astype(np.float32) / 45.0) * 255.0, 0, 255).astype(np.uint8)

arr[:, :, 3] = alpha
out = Image.fromarray(arr, "RGBA")
bbox = out.getbbox()
if bbox:
    pad = 8
    x0 = max(0, bbox[0] - pad)
    y0 = max(0, bbox[1] - pad)
    x1 = min(w, bbox[2] + pad)
    y1 = min(h, bbox[3] + pad)
    out = out.crop((x0, y0, x1, y1))

# Resize nicely to match original ~1129x586 scale
target_w = 1129
target_h = int(round(out.height * (target_w / out.width)))
out = out.resize((target_w, target_h), Image.LANCZOS)
out.save(dst, "PNG")
print("Saved transparent logo:", dst, out.size)
