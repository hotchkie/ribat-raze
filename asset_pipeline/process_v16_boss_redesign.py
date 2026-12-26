#!/usr/bin/env python3
"""Reprocess only boss_02, boss_04, boss_05 redesigned raw sheets through the v16 pipeline."""
import json
import os
import sys

sys.path.insert(0, "/workspace/ribat-raze/asset_pipeline")
import process_v16_sprites as pipe
from PIL import Image, ImageDraw

RAW = {
    "boss_02_juggernaut": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/b6dab911f7a4e8718f4fdb24afbc4a7c3c6b858673d843e7cb7676b3029e0366.jpg",
    "boss_04_sniper_captain": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/b8641361b7186575f92bbb7acf855e6c251dc300a56dea364d922756eb08e82c.jpg",
    "boss_05_demolitionist": "/cursor/stores/user/grok-bot/agents/40f79947-34c0-463d-aa0f-b04aceac4725/assets/c0945c15c1e3c4b2027d59654c64d2af4a315e11991ad96d087332a603ccfbfb.jpg",
}

# The redesigned juggernaut sheet has 6 clean rows, so do not use the old 5-row split.
_orig_process = pipe.process_character

def process_character(char_id, raw_path, is_boss=False, palette_variant=""):
    if char_id == "boss_02_juggernaut":
        # Temporarily pretend it is not the old 5-row juggernaut by processing under a neutral id,
        # then save under the real name. Easier: monkeypatch the special-case by renaming check.
        pass
    return _orig_process(char_id, raw_path, is_boss=is_boss, palette_variant=palette_variant)


def process_six_row(char_id, raw_path, drop_last_defeat=False):
    im = Image.open(raw_path)
    rgba = pipe.remove_white_bg_floodfill(im)
    import numpy as np
    arr = np.array(rgba)
    mask = arr[:, :, 3] > 32
    row_proj = mask.sum(axis=1)
    row_bands = pipe.find_exact_rows(row_proj, target_rows=6)
    raw_rows = []
    for r_idx in range(6):
        if r_idx < len(row_bands):
            y0, y1 = row_bands[r_idx]
            raw_rows.append(pipe.segment_row_sprites(arr[y0:y1], pipe.ROW_COUNTS[r_idx]))
        else:
            raw_rows.append([])

    if drop_last_defeat and len(raw_rows[5]) > 4:
        raw_rows[5] = raw_rows[5][:-1]

    norm_rows = [pipe.normalize_frame_count(raw_rows[r], pipe.ROW_COUNTS[r], r) for r in range(6)]
    idle_heights = [f.height for f in norm_rows[0] if f.height > 20]
    ref_h = float(np.median(idle_heights)) if idle_heights else 110.0
    scale = 160.0 / ref_h

    sheet = Image.new("RGBA", (pipe.CELL * pipe.COLS, pipe.CELL * pipe.ROWS), (0, 0, 0, 0))
    jump_lifts = [0, 14, 26, 0]
    bottoms = []
    for r_idx in range(pipe.ROWS):
        for c_idx, spr in enumerate(norm_rows[r_idx]):
            nw = max(1, int(round(spr.width * scale)))
            nh = max(1, int(round(spr.height * scale)))
            if nw > pipe.CELL - 8 or nh > pipe.CELL - 12:
                fit = min((pipe.CELL - 8) / nw, (pipe.CELL - 12) / nh)
                nw = max(1, int(round(nw * fit)))
                nh = max(1, int(round(nh * fit)))
            spr_r = spr.resize((nw, nh), Image.LANCZOS)
            s_arr = np.array(spr_r)
            s_mask = s_arr[:, :, 3] > 64
            com_x = float(np.mean(np.where(s_mask)[1])) if s_mask.any() else nw * 0.5
            px = int(round(pipe.CELL * 0.5 - com_x))
            px = max(2, min(pipe.CELL - nw - 2, px))
            lift = jump_lifts[c_idx] if r_idx == 3 else (4 if r_idx == 4 else 0)
            py = pipe.FLOOR_Y - lift - nh
            py = max(2, min(pipe.CELL - nh - 2, py))
            sheet.paste(spr_r, (c_idx * pipe.CELL + px, r_idx * pipe.CELL + py), spr_r)
            bottoms.append((r_idx, c_idx, py + nh, lift))

    out_path = os.path.join(pipe.OUT_DIR, f"{char_id}.png")
    sheet.save(out_path, "PNG", optimize=True)
    return out_path, [len(r) for r in raw_rows], bottoms


def build_boss_previews():
    btile = 280
    grid6 = Image.new("RGB", (btile * 3, btile * 2 + 44), (48, 38, 34))
    d6 = ImageDraw.Draw(grid6)
    d6.rectangle([0, 0, btile * 3, 44], fill=(28, 22, 20))
    d6.text((16, 14), "RIBAT RAZE - 6 UNIQUE 2D HAND-PAINTED BOSSES", fill=(255, 210, 125))
    for i, cid in enumerate(pipe.BOSS_IDS):
        sheet = Image.open(os.path.join(pipe.OUT_DIR, f"{cid}.png")).convert("RGBA")
        f0 = sheet.crop((0, 0, pipe.CELL, pipe.CELL)).resize((224, 224), Image.LANCZOS)
        gx = (i % 3) * btile
        gy = 44 + (i // 3) * btile
        d6.rectangle([gx + 10, gy + 10, gx + btile - 10, gy + btile - 10], fill=(224, 204, 174), outline=(170, 125, 65), width=3)
        d6.line([(gx + 24, gy + 238), (gx + btile - 24, gy + 238)], fill=(150, 120, 82), width=2)
        grid6.paste(f0, (gx + (btile - 224) // 2, gy + 28), f0)
        d6.rectangle([gx + 12, gy + 12, gx + 200, gy + 34], fill=(42, 24, 20))
        d6.text((gx + 18, gy + 17), cid, fill=(255, 215, 130))
    grid6.save(os.path.join(pipe.PREVIEW_DIR, "v015_6_bosses_lineup.png"), "PNG")

    showcase_ids = ["boss_02_juggernaut", "boss_04_sniper_captain", "boss_05_demolitionist"]
    titles = [
        "Boss 02 - Heavy Desert Machine-Gunner",
        "Boss 04 - Desert Marksman",
        "Boss 05 - Heavy Rocketeer",
    ]
    pad = 24
    col_w = 576
    col_h = 576
    label_w = 110
    total_w = label_w + len(showcase_ids) * col_w + (len(showcase_ids) + 1) * pad
    total_h = col_h + 90
    canvas = Image.new("RGB", (total_w, total_h), (34, 38, 46))
    draw = ImageDraw.Draw(canvas)
    for r in range(pipe.ROWS):
        ry = 60 + r * (col_h // pipe.ROWS)
        floor_y_scaled = ry + int(pipe.FLOOR_Y * 0.5)
        draw.line([(label_w, floor_y_scaled), (total_w - pad, floor_y_scaled)], fill=(80, 96, 118), width=1)
        draw.text((14, ry + 36), pipe.ROW_NAMES[r], fill=(235, 220, 175))
    for idx, cid in enumerate(showcase_ids):
        sheet = Image.open(os.path.join(pipe.OUT_DIR, f"{cid}.png")).convert("RGBA")
        scaled = sheet.resize((col_w, col_h), Image.LANCZOS)
        ox = label_w + pad + idx * (col_w + pad)
        oy = 60
        draw.rectangle([ox - 4, oy - 4, ox + col_w + 4, oy + col_h + 4], outline=(90, 100, 118), width=2)
        draw.text((ox + 8, 22), titles[idx], fill=(255, 240, 200))
        canvas.paste(scaled, (ox, oy), scaled)
    canvas.save(os.path.join(pipe.PREVIEW_DIR, "v015_bosses_245_showcase.png"), "PNG")


def main():
    paths_json = "/workspace/ribat-raze/asset_pipeline/sprite_raw_paths.json"
    with open(paths_json) as f:
        raw_paths = json.load(f)
    raw_paths.update(RAW)
    with open(paths_json, "w") as f:
        json.dump(raw_paths, f, indent=2)

    for cid, path in RAW.items():
        out, counts, bottoms = process_six_row(cid, path, drop_last_defeat=(cid == "boss_02_juggernaut"))
        print(f"OK {cid} raw_rows={counts} -> {out}")
        # report floor contact: bottom of opaque pixels per cell
        sheet = Image.open(out).convert("RGBA")
        import numpy as np
        a = np.array(sheet)[:, :, 3]
        for r in range(6):
            row_bottoms = []
            for c in range(pipe.ROW_COUNTS[r]):
                cell = a[r * 192:(r + 1) * 192, c * 192:(c + 1) * 192]
                ys = np.where(cell > 32)[0]
                row_bottoms.append(int(ys.max()) if len(ys) else -1)
            print(f"  row {r} bottoms={row_bottoms}")

    build_boss_previews()
    print("PREVIEWS UPDATED")


if __name__ == "__main__":
    main()
