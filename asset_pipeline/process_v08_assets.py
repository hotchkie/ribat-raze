#!/usr/bin/env python3
import os
import numpy as np
from PIL import Image, ImageFilter
from collections import deque

UI = "/workspace/ribat-raze/assets/ui"
os.makedirs(UI, exist_ok=True)

INTACT = "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/7c2dfa9e4f228b9275b65dc8a469ddb1d88de8e5508082eb83827e1a894e45ea.jpg"
BLASTED = "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/b0f59144684b87fb18d062e577f5a1cfc69af1ba0bd0986ac3713adbc40a432e.jpg"
SHEET = "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/dd85c99441f83bed77fc1e2418db91b17f7880ff17418354279697814dce4c33.jpg"
LOADS = {
    "loading_screen_1.png": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/2f715a0801546749b2a976cf9a56b10c45cda50fc497eda88906e6fe22788137.jpg",
    "loading_screen_2.png": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/ac30eb8c1ac133cc46c5dd282081693821b4ab78c0df082d52aca3f46f4423ce.jpg",
    "loading_screen_3.png": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/3ee1029b0c1faf7ed33d86814a47dd3521cabd0c88b696613877c111688e30df.jpg",
}

def save_portrait(src, name):
    im = Image.open(src).convert("RGB")
    im = im.resize((1080, 1920), Image.LANCZOS)
    im.save(os.path.join(UI, name))
    print(name, im.size)

save_portrait(INTACT, "splash_ribat_intact.png")
save_portrait(BLASTED, "splash_ribat_blasted.png")
for n, p in LOADS.items():
    save_portrait(p, n)

sheet = Image.open(SHEET).convert("RGB")
arr = np.array(sheet)
H, W = arr.shape[:2]
r = arr[:,:,0].astype(int); g = arr[:,:,1].astype(int); b = arr[:,:,2].astype(int)
# chroma green
green = (g > 140) & (g > r + 40) & (g > b + 40)
fg = ~green

# connected components of foreground
visited = np.zeros((H, W), dtype=bool)
comps = []
ys, xs = np.where(fg)
# sample scan
for y in range(0, H, 2):
    for x in range(0, W, 2):
        if fg[y, x] and not visited[y, x]:
            q = deque([(y, x)])
            visited[y, x] = True
            pts = []
            minx=maxx=x; miny=maxy=y
            while q:
                cy, cx = q.popleft()
                pts.append((cy, cx))
                if cx < minx: minx = cx
                if cx > maxx: maxx = cx
                if cy < miny: miny = cy
                if cy > maxy: maxy = cy
                for dy, dx in ((-1,0),(1,0),(0,-1),(0,1),(-1,-1),(-1,1),(1,-1),(1,1)):
                    ny, nx = cy+dy, cx+dx
                    if 0 <= ny < H and 0 <= nx < W and fg[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        q.append((ny, nx))
            if len(pts) > 800:
                comps.append((len(pts), minx, miny, maxx, maxy, pts))

comps.sort(key=lambda c: (c[2]//80, c[1]))
print("components:", len(comps))
for c in comps:
    print(c[0], "bbox", c[1], c[2], c[3], c[4])

def extract(comp, pad=8):
    _, minx, miny, maxx, maxy, pts = comp
    mask = np.zeros((H, W), dtype=np.uint8)
    for y, x in pts:
        mask[y, x] = 255
    # include nearby foreground pixels skipped by stride: dilate slightly then intersect fg
    mimg = Image.fromarray(mask).filter(ImageFilter.MaxFilter(5))
    mask = np.array(mimg)
    mask = np.where(fg, mask, 0).astype(np.uint8)
    # feather
    alpha = Image.fromarray(mask).filter(ImageFilter.GaussianBlur(0.7))
    rgba = sheet.convert("RGBA")
    rgba.putalpha(alpha)
    x0 = max(0, minx - pad); y0 = max(0, miny - pad)
    x1 = min(W, maxx + pad); y1 = min(H, maxy + pad)
    return rgba.crop((x0, y0, x1, y1))

# Identify by position
# Expect roughly:
# top-left fighter, top-right fighter
# mid-left fighter, scimitar, bricks
# bottom fireball, missile
named = {}
for c in comps:
    cx = (c[1]+c[3])/2
    cy = (c[2]+c[4])/2
    named.setdefault("all", []).append((cx, cy, c))

# sort and assign heuristically by quadrants
items = [( (c[1]+c[3])/2, (c[2]+c[4])/2, c) for c in comps]
items.sort(key=lambda t: (t[1], t[0]))
for i, (cx, cy, c) in enumerate(items):
    print(i, "center", round(cx), round(cy), "size", c[3]-c[1], c[4]-c[2])
