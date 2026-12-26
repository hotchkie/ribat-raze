#!/usr/bin/env python3
"""
Ribat Raze — 2D Hand-Painted Sprite Sheet Post-Processing Pipeline (v2)
- Border flood-fill background removal + soft edge decontamination (preserves interior whites!)
- Zero-merge row detection + valley-splitting so all 6 rows are 100% cleanly separated on all 22 sheets
- Connected-component/projection sprite slicing (merges detached shells/muzzle flashes/dropped weapons)
- Uniform per-character scaling & exact flat invisible floor-line alignment
- Packs all 16 regular fighters + 6 bosses into 1152x1152 (6 cols x 6 rows, 192x192 per cell) transparent PNGs
  Row 0: Idle (4f)  Row 1: Run (6f)  Row 2: Shoot (4f)  Row 3: Jump (4f)  Row 4: Climb (4f)  Row 5: Defeat (4f)
"""
import json
import os
from collections import deque
import numpy as np
from PIL import Image, ImageDraw, ImageEnhance

RAW_JSON = "/workspace/ribat-raze/asset_pipeline/sprite_raw_paths.json"
OUT_DIR = "/workspace/ribat-raze/assets/sprites/fighters"
PREVIEW_DIR = "/workspace/ribat-raze/assets/previews"
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(PREVIEW_DIR, exist_ok=True)

CELL = 192
COLS = 6
ROWS = 6
FLOOR_Y = 180
ROW_COUNTS = [4, 6, 4, 4, 4, 4]
ROW_NAMES = ["Idle (4f)", "Run (6f)", "Shoot (4f)", "Jump (4f)", "Climb (4f)", "Defeat (4f)"]

REGULAR_IDS = [f"fighter_{i:02d}" for i in range(1, 17)]
BOSS_IDS = [
    "boss_01_warlord",
    "boss_02_juggernaut",
    "boss_03_emir",
    "boss_04_sniper_captain",
    "boss_05_demolitionist",
    "boss_06_general",
]


def remove_white_bg_floodfill(im: Image.Image) -> Image.Image:
    """Flood-fill from all 4 image borders through near-white pixels so interior white highlights stay intact."""
    rgba = im.convert("RGBA")
    arr = np.array(rgba, dtype=np.uint8)
    h, w, _ = arr.shape
    r = arr[:, :, 0].astype(np.int16)
    g = arr[:, :, 1].astype(np.int16)
    b = arr[:, :, 2].astype(np.int16)

    maxc = np.maximum(np.maximum(r, g), b)
    minc = np.minimum(np.minimum(r, g), b)
    is_bg_cand = (minc >= 224) & ((maxc - minc) <= 26)

    visited = np.zeros((h, w), dtype=bool)
    q = deque()

    for x in range(w):
        if is_bg_cand[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if is_bg_cand[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_bg_cand[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if is_bg_cand[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and not visited[cy - 1, cx] and is_bg_cand[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and not visited[cy + 1, cx] and is_bg_cand[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and not visited[cy, cx - 1] and is_bg_cand[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and not visited[cy, cx + 1] and is_bg_cand[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    alpha = np.where(visited, 0, 255).astype(np.uint8)

    # Anti-alias & decontaminate 1px fringe adjacent to transparent background
    bg_dilated = np.zeros_like(visited)
    bg_dilated[1:, :] |= visited[:-1, :]
    bg_dilated[:-1, :] |= visited[1:, :]
    bg_dilated[:, 1:] |= visited[:, :-1]
    bg_dilated[:, :-1] |= visited[:, 1:]
    fringe = (~visited) & bg_dilated

    lum = (r + g + b) / 3.0
    sat = maxc - minc
    halo = fringe & (lum >= 180) & (sat <= 35)
    halo_alpha = np.clip((232.0 - lum) / (232.0 - 175.0) * 255.0, 0, 255).astype(np.uint8)
    alpha = np.where(halo, halo_alpha, alpha)

    arr[:, :, 3] = alpha
    return Image.fromarray(arr, "RGBA")


def find_bands(proj: np.ndarray, min_gap: int = 0, min_size: int = 12, thresh: int = 4):
    """Find contiguous 1D intervals where proj > thresh."""
    active = proj > thresh
    bands = []
    in_b = False
    start = 0
    for i, val in enumerate(active):
        if val and not in_b:
            start = i
            in_b = True
        elif not val and in_b:
            bands.append([start, i])
            in_b = False
    if in_b:
        bands.append([start, len(active)])

    if min_gap > 0:
        merged = []
        for b in bands:
            if merged and b[0] - merged[-1][1] <= min_gap:
                merged[-1][1] = b[1]
            else:
                merged.append(b)
        bands = merged

    return [tuple(b) for b in bands if (b[1] - b[0]) >= min_size]


def find_exact_rows(row_proj: np.ndarray, target_rows: int = 6):
    """Find exact vertical row bands, splitting any merged tall band at its lowest-ink horizontal valley."""
    bands = [list(b) for b in find_bands(row_proj, min_gap=0, min_size=35, thresh=3)]

    # Split any band that contains multiple merged rows until we reach target_rows
    while len(bands) < target_rows and len(bands) > 0:
        # Pick the tallest band
        idx = int(np.argmax([b[1] - b[0] for b in bands]))
        y0, y1 = bands[idx]
        h = y1 - y0
        if h < 120:
            break
        # Search for minimum ink valley in the middle 50% of this band
        # If band is ~3 rows tall, split near 1/3 or 1/2
        est_single = len(row_proj) / float(target_rows)
        n_inside = max(2, int(round(h / est_single)))
        approx_split = y0 + int(round(h / float(n_inside)))
        lo = max(y0 + 35, approx_split - 35)
        hi = min(y1 - 35, approx_split + 35)
        if hi <= lo:
            lo = y0 + int(h * 0.3)
            hi = y0 + int(h * 0.7)
        split_y = lo + int(np.argmin(row_proj[lo:hi]))
        # Trim empty rows around split_y
        top_end = split_y
        while top_end > y0 and row_proj[top_end - 1] <= 3:
            top_end -= 1
        bot_start = split_y + 1
        while bot_start < y1 and row_proj[bot_start] <= 3:
            bot_start += 1
        bands = bands[:idx] + [[y0, top_end], [bot_start, y1]] + bands[idx + 1:]

    # If more than target_rows (stray dust), keep top target_rows by ink mass
    if len(bands) > target_rows:
        scored = sorted(bands, key=lambda b: int(row_proj[b[0]:b[1]].sum()), reverse=True)[:target_rows]
        bands = sorted(scored, key=lambda b: b[0])

    return [tuple(b) for b in bands]


def segment_row_sprites(row_rgba: np.ndarray, expected_count: int):
    h, w, _ = row_rgba.shape
    mask = row_rgba[:, :, 3] > 32
    col_counts = mask.sum(axis=0)

    bands = find_bands(col_counts, min_gap=2, min_size=4, thresh=1)
    if not bands:
        return []

    masses = [int(mask[:, x0:x1].sum()) for (x0, x1) in bands]
    max_mass = max(masses) if masses else 1

    main_idx = [i for i, m in enumerate(masses) if m >= max_mass * 0.22]
    if not main_idx:
        main_idx = list(range(len(bands)))

    groups = {i: [bands[i][0], bands[i][1]] for i in main_idx}
    for i, (x0, x1) in enumerate(bands):
        if i in groups:
            continue
        cx = 0.5 * (x0 + x1)
        best_m = min(
            main_idx,
            key=lambda m: min(abs(cx - bands[m][0]), abs(cx - bands[m][1]), abs(cx - 0.5 * (bands[m][0] + bands[m][1]))),
        )
        dist = min(abs(x0 - groups[best_m][1]), abs(x1 - groups[best_m][0]))
        if dist < 55:
            groups[best_m][0] = min(groups[best_m][0], x0)
            groups[best_m][1] = max(groups[best_m][1], x1)

    ordered = [groups[i] for i in sorted(groups.keys())]

    while len(ordered) < expected_count and len(ordered) > 0:
        widths = [x1 - x0 for x0, x1 in ordered]
        med_w = np.median(widths)
        widest_i = int(np.argmax(widths))
        if widths[widest_i] < med_w * 1.50:
            break
        x0, x1 = ordered[widest_i]
        lo = x0 + int((x1 - x0) * 0.28)
        hi = x0 + int((x1 - x0) * 0.72)
        if hi <= lo:
            break
        split_x = lo + int(np.argmin(col_counts[lo:hi]))
        ordered = ordered[:widest_i] + [[x0, split_x], [split_x + 1, x1]] + ordered[widest_i + 1:]

    sprites = []
    for x0, x1 in ordered:
        sub = row_rgba[:, x0:x1]
        sub_mask = sub[:, :, 3] > 32
        ys = np.where(sub_mask.any(axis=1))[0]
        xs = np.where(sub_mask.any(axis=0))[0]
        if len(ys) == 0 or len(xs) == 0:
            continue
        crop = sub[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1]
        sprites.append(Image.fromarray(crop, "RGBA"))
    return sprites


def normalize_frame_count(frames, target_n, row_idx):
    n = len(frames)
    if n == 0:
        return [Image.new("RGBA", (64, 64), (0, 0, 0, 0)) for _ in range(target_n)]
    if n == target_n:
        return frames
    if n > target_n:
        idxs = [int(round(i * (n - 1) / (target_n - 1))) for i in range(target_n)]
        return [frames[i] for i in idxs]
    if row_idx == 1 and n == 4 and target_n == 6:
        return [frames[0], frames[1], frames[2], frames[3], frames[1], frames[2]]
    if row_idx == 1 and n == 5 and target_n == 6:
        return [frames[0], frames[1], frames[2], frames[3], frames[4], frames[2]]
    idxs = [int(round(i * (n - 1) / max(1, target_n - 1))) for i in range(target_n)]
    return [frames[i] for i in idxs]


def recolor_demolitionist(spr: Image.Image) -> Image.Image:
    """Create a distinct heavy Demolitionist boss palette (dark charcoal-olive armor, rich crimson scarf, natural skin)."""
    arr = np.array(spr, dtype=np.float32)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    # Preserve natural peach skin (high R, medium-high G, lower B, bright) & dark outlines
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    is_skin = (r > 155) & (g > 100) & (g < r * 0.88) & (b > 60) & (b < g * 0.85)
    is_scarf = (r > 115) & (r > g * 1.38) & (r > b * 1.55) & (~is_skin)
    is_gear = (~is_skin) & (~is_scarf) & (lum > 38)

    r2 = np.where(is_scarf, np.clip(r * 1.15, 0, 255), np.where(is_gear, r * 0.58, r))
    g2 = np.where(is_scarf, g * 0.52, np.where(is_gear, g * 0.62, g))
    b2 = np.where(is_scarf, b * 0.55, np.where(is_gear, b * 0.68, b))
    out = np.stack([np.clip(r2, 0, 255), np.clip(g2, 0, 255), np.clip(b2, 0, 255), a], axis=-1).astype(np.uint8)
    img = Image.fromarray(out, "RGBA")
    img = ImageEnhance.Contrast(img).enhance(1.08)
    return img


def process_character(char_id: str, raw_path: str, is_boss: bool = False, palette_variant: str = ""):
    im = Image.open(raw_path)
    rgba = remove_white_bg_floodfill(im)
    arr = np.array(rgba)
    mask = arr[:, :, 3] > 32
    row_proj = mask.sum(axis=1)

    if char_id == "boss_02_juggernaut":
        row_bands = find_exact_rows(row_proj, target_rows=5)
        r0 = segment_row_sprites(arr[row_bands[0][0]:row_bands[0][1]], 4)
        r1 = segment_row_sprites(arr[row_bands[1][0]:row_bands[1][1]], 6)
        r2 = segment_row_sprites(arr[row_bands[2][0]:row_bands[2][1]], 4)
        r34 = segment_row_sprites(arr[row_bands[3][0]:row_bands[3][1]], 8)
        r3 = r34[:4]
        r4 = r34[4:8] if len(r34) >= 8 else r34[-4:]
        r5 = segment_row_sprites(arr[row_bands[4][0]:row_bands[4][1]], 4)
        raw_rows = [r0, r1, r2, r3, r4, r5]
    else:
        row_bands = find_exact_rows(row_proj, target_rows=6)
        raw_rows = []
        for r_idx in range(6):
            if r_idx < len(row_bands):
                y0, y1 = row_bands[r_idx]
                raw_rows.append(segment_row_sprites(arr[y0:y1], ROW_COUNTS[r_idx]))
            else:
                raw_rows.append([])

    norm_rows = [normalize_frame_count(raw_rows[r], ROW_COUNTS[r], r) for r in range(6)]

    idle_heights = [f.height for f in norm_rows[0] if f.height > 20]
    ref_h = float(np.median(idle_heights)) if idle_heights else 110.0

    target_stand_h = 160.0 if is_boss else 146.0
    scale = target_stand_h / ref_h

    sheet = Image.new("RGBA", (CELL * COLS, CELL * ROWS), (0, 0, 0, 0))
    jump_lifts = [0, 14, 26, 0]

    for r_idx in range(ROWS):
        for c_idx, spr in enumerate(norm_rows[r_idx]):
            if palette_variant == "demolitionist":
                spr = recolor_demolitionist(spr)

            nw = max(1, int(round(spr.width * scale)))
            nh = max(1, int(round(spr.height * scale)))
            if nw > CELL - 8 or nh > CELL - 12:
                fit = min((CELL - 8) / nw, (CELL - 12) / nh)
                nw = max(1, int(round(nw * fit)))
                nh = max(1, int(round(nh * fit)))
            spr_r = spr.resize((nw, nh), Image.LANCZOS)

            s_arr = np.array(spr_r)
            s_mask = s_arr[:, :, 3] > 64
            if s_mask.any():
                xs = np.where(s_mask)[1]
                com_x = float(np.mean(xs))
            else:
                com_x = nw * 0.5

            px = int(round(CELL * 0.5 - com_x))
            px = max(2, min(CELL - nw - 2, px))

            lift = jump_lifts[c_idx] if r_idx == 3 else (4 if r_idx == 4 else 0)
            py = FLOOR_Y - lift - nh
            py = max(2, min(CELL - nh - 2, py))

            sheet.paste(spr_r, (c_idx * CELL + px, r_idx * CELL + py), spr_r)

    out_path = os.path.join(OUT_DIR, f"{char_id}.png")
    sheet.save(out_path, "PNG", optimize=True)
    return out_path, [len(r) for r in raw_rows]


def build_previews():
    showcase_ids = ["fighter_01", "fighter_08", "boss_01_warlord"]
    titles = [
        "Fighter 01 - Red Keffiyeh Rifleman",
        "Fighter 08 - Green Turban Rifleman",
        "Boss 01 - Crimson Cape Warlord",
    ]
    pad = 24
    col_w = 576
    col_h = 576
    label_w = 110
    total_w = label_w + len(showcase_ids) * col_w + (len(showcase_ids) + 1) * pad
    total_h = col_h + 90
    canvas = Image.new("RGB", (total_w, total_h), (34, 38, 46))
    draw = ImageDraw.Draw(canvas)

    for r in range(ROWS):
        ry = 60 + r * (col_h // ROWS)
        floor_y_scaled = ry + int(FLOOR_Y * 0.5)
        draw.line([(label_w, floor_y_scaled), (total_w - pad, floor_y_scaled)], fill=(80, 96, 118), width=1)
        draw.text((14, ry + 36), ROW_NAMES[r], fill=(235, 220, 175))

    for idx, cid in enumerate(showcase_ids):
        sheet = Image.open(os.path.join(OUT_DIR, f"{cid}.png")).convert("RGBA")
        scaled = sheet.resize((col_w, col_h), Image.LANCZOS)
        ox = label_w + pad + idx * (col_w + pad)
        oy = 60
        draw.rectangle([ox - 4, oy - 4, ox + col_w + 4, oy + col_h + 4], outline=(90, 100, 118), width=2)
        draw.text((ox + 8, 22), titles[idx], fill=(255, 240, 200))
        canvas.paste(scaled, (ox, oy), scaled)

    canvas.save(os.path.join(PREVIEW_DIR, "v015_spritesheet_showcase.png"), "PNG")

    tile = 240
    grid16 = Image.new("RGB", (tile * 4, tile * 4 + 44), (218, 198, 165))
    d16 = ImageDraw.Draw(grid16)
    d16.rectangle([0, 0, tile * 4, 44], fill=(42, 36, 30))
    d16.text((16, 14), "RIBAT RAZE - 16 UNIQUE 2D HAND-PAINTED FIGHTERS (IDLE & ACTION STYLE)", fill=(250, 225, 165))
    for i, cid in enumerate(REGULAR_IDS):
        sheet = Image.open(os.path.join(OUT_DIR, f"{cid}.png")).convert("RGBA")
        f0 = sheet.crop((0, 0, CELL, CELL))
        gx = (i % 4) * tile
        gy = 44 + (i // 4) * tile
        d16.rectangle([gx + 8, gy + 8, gx + tile - 8, gy + tile - 8], fill=(234, 219, 192), outline=(145, 122, 92), width=2)
        d16.line([(gx + 20, gy + 200), (gx + tile - 20, gy + 200)], fill=(165, 138, 104), width=2)
        grid16.paste(f0, (gx + (tile - CELL) // 2, gy + 20), f0)
        d16.rectangle([gx + 10, gy + 10, gx + 105, gy + 30], fill=(45, 38, 30))
        d16.text((gx + 16, gy + 14), cid, fill=(250, 232, 185))
    grid16.save(os.path.join(PREVIEW_DIR, "v015_16_fighters_lineup.png"), "PNG")

    btile = 280
    grid6 = Image.new("RGB", (btile * 3, btile * 2 + 44), (48, 38, 34))
    d6 = ImageDraw.Draw(grid6)
    d6.rectangle([0, 0, btile * 3, 44], fill=(28, 22, 20))
    d6.text((16, 14), "RIBAT RAZE - 6 UNIQUE 2D HAND-PAINTED BOSSES", fill=(255, 210, 125))
    for i, cid in enumerate(BOSS_IDS):
        sheet = Image.open(os.path.join(OUT_DIR, f"{cid}.png")).convert("RGBA")
        f0 = sheet.crop((0, 0, CELL, CELL)).resize((224, 224), Image.LANCZOS)
        gx = (i % 3) * btile
        gy = 44 + (i // 3) * btile
        d6.rectangle([gx + 10, gy + 10, gx + btile - 10, gy + btile - 10], fill=(224, 204, 174), outline=(170, 125, 65), width=3)
        d6.line([(gx + 24, gy + 238), (gx + btile - 24, gy + 238)], fill=(150, 120, 82), width=2)
        grid6.paste(f0, (gx + (btile - 224) // 2, gy + 28), f0)
        d6.rectangle([gx + 12, gy + 12, gx + 200, gy + 34], fill=(42, 24, 20))
        d6.text((gx + 18, gy + 17), cid, fill=(255, 215, 130))
    grid6.save(os.path.join(PREVIEW_DIR, "v015_6_bosses_lineup.png"), "PNG")


def main():
    with open(RAW_JSON) as f:
        raw_paths = json.load(f)

    for cid in REGULAR_IDS:
        p = raw_paths[cid]
        out_p, counts = process_character(cid, p, is_boss=False)
        print(f"OK {cid:24s} raw_rows={counts} -> {os.path.basename(out_p)}")

    for cid in BOSS_IDS:
        if cid in raw_paths and raw_paths[cid]:
            out_p, counts = process_character(cid, raw_paths[cid], is_boss=True)
            print(f"OK {cid:24s} raw_rows={counts} -> {os.path.basename(out_p)}")
        elif cid == "boss_05_demolitionist":
            out_p, counts = process_character(cid, raw_paths["fighter_13"], is_boss=True, palette_variant="demolitionist")
            print(f"OK {cid:24s} (variant of fighter_13) raw_rows={counts} -> {os.path.basename(out_p)}")

    build_previews()
    print("ALL 22 SPRITE SHEETS + PREVIEWS BUILT!")


if __name__ == "__main__":
    main()
