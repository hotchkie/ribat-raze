#!/usr/bin/env python3
import os
import numpy as np
from PIL import Image, ImageFilter
from collections import deque

UI = "/workspace/ribat-raze/assets/ui"
SHEET = "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/dd85c99441f83bed77fc1e2418db91b17f7880ff17418354279697814dce4c33.jpg"
sheet = Image.open(SHEET).convert("RGB")
arr = np.array(sheet)
H, W = arr.shape[:2]
r = arr[:,:,0].astype(int); g = arr[:,:,1].astype(int); b = arr[:,:,2].astype(int)
green = (g > 140) & (g > r + 40) & (g > b + 40)
fg = ~green

visited = np.zeros((H, W), dtype=bool)
comps = []
for y in range(H):
    for x in range(W):
        if fg[y, x] and not visited[y, x]:
            q = deque([(y, x)])
            visited[y, x] = True
            pts = []
            minx=maxx=x; miny=maxy=y
            while q:
                cy, cx = q.popleft()
                pts.append((cy, cx))
                minx = min(minx, cx); maxx = max(maxx, cx)
                miny = min(miny, cy); maxy = max(maxy, cy)
                for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
                    ny, nx = cy+dy, cx+dx
                    if 0 <= ny < H and 0 <= nx < W and fg[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        q.append((ny, nx))
            if len(pts) > 800:
                comps.append((len(pts), minx, miny, maxx, maxy))

def extract(bbox, pad=10):
    _, minx, miny, maxx, maxy = bbox
    mask = np.zeros((H, W), dtype=bool)
    # flood this component from a seed inside bbox that is fg
    seed = None
    for y in range(miny, maxy+1):
        for x in range(minx, maxx+1):
            if fg[y, x]:
                seed = (y, x)
                break
        if seed: break
    q = deque([seed])
    seen = set([seed])
    while q:
        cy, cx = q.popleft()
        mask[cy, cx] = True
        for dy, dx in ((-1,0),(1,0),(0,-1),(0,1)):
            ny, nx = cy+dy, cx+dx
            if 0 <= ny < H and 0 <= nx < W and fg[ny, nx] and (ny, nx) not in seen:
                seen.add((ny, nx))
                q.append((ny, nx))
    # despill green fringe: reduce green channel where alpha edge
    alpha = Image.fromarray((mask*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))
    rgba = np.dstack([arr.copy(), np.array(alpha)])
    # despill
    a = rgba[:,:,3]
    edge = (a > 0) & (a < 250)
    gg = rgba[:,:,1].astype(int)
    rr = rgba[:,:,0].astype(int)
    bb = rgba[:,:,2].astype(int)
    spill = edge & (gg > rr + 20) & (gg > bb + 20)
    rgba[:,:,1] = np.where(spill, np.minimum(gg, (rr+bb)//2 + 8), gg).astype(np.uint8)
    out = Image.fromarray(rgba, "RGBA")
    x0 = max(0, minx-pad); y0 = max(0, miny-pad)
    x1 = min(W, maxx+pad+1); y1 = min(H, maxy+pad+1)
    return out.crop((x0, y0, x1, y1))

# map by bbox origin
by_origin = {(c[1], c[2]): c for c in comps}
mapping = {
    "splash_fighter_1.png": (63, 54),
    "splash_fighter_2.png": (588, 88),
    "splash_fighter_3.png": (87, 407),
    "splash_scimitar.png": (514, 404),
    "splash_brick_1.png": (728, 452),
    "splash_brick_2.png": (669, 556),
    "splash_brick_3.png": (811, 524),
    "splash_fireball.png": (109, 666),
    "splash_missile.png": (595, 729),
}
for name, key in mapping.items():
    c = by_origin.get(key)
    if c is None:
        # nearest
        c = min(comps, key=lambda cc: abs(cc[1]-key[0]) + abs(cc[2]-key[1]))
        print("nearest for", name, c[1], c[2])
    img = extract(c)
    img.save(os.path.join(UI, name))
    print(name, img.size, "alpha corners", img.getpixel((0,0))[3], img.getpixel((img.size[0]-1, 0))[3])
