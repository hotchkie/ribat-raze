#!/usr/bin/env python3
"""Build Android adaptive launcher icons so the full Ribat Raid artwork,
including the RIBAT RAID title, stays inside the launcher safe zone.

Android draws adaptive layers on a 108 dp canvas and launchers mask to the
center 72 dp. A circular mask's guaranteed safe zone is the center 66 dp.

The master assets/ui/app_icon.png is left unchanged. Splash art is not touched.
"""
import os
import numpy as np
from PIL import Image, ImageFilter

ROOT = "/workspace/ribat-raze"
OUT = os.path.join(ROOT, "assets/ui")
MASTER = os.path.join(OUT, "app_icon.png")

C = 432
S = 220
DY = -8
OFFX = (C - S) // 2
OFFY = (C - S) // 2 + DY


def smooth1d(v, k):
    ker = np.hanning(k)
    ker /= ker.sum()
    pad = k // 2
    return np.stack(
        [np.convolve(np.pad(v[:, c], pad, mode="edge"), ker, mode="valid") for c in range(v.shape[1])],
        axis=1,
    )


def build_background(art):
    left = smooth1d(art[:, :10].mean(axis=1), 121)
    right = smooth1d(art[:, -10:].mean(axis=1), 121)
    top = smooth1d(art[:8, :].mean(axis=0), 71)
    side = 18
    sand = np.median(
        np.concatenate(
            [
                art[int(S * 0.62) : int(S * 0.78), :side].reshape(-1, 3),
                art[int(S * 0.62) : int(S * 0.78), -side:].reshape(-1, 3),
            ]
        ),
        axis=0,
    )
    bottom_side = np.median(
        np.concatenate([art[-4:, :side].reshape(-1, 3), art[-4:, -side:].reshape(-1, 3)]),
        axis=0,
    )

    bg = np.zeros((C, C, 3), np.float32)
    for y in range(C):
        ay = int(np.clip(y - OFFY, 0, S - 1))
        for x in range(C):
            ax = int(np.clip(x - OFFX, 0, S - 1))
            inside_x = OFFX <= x < OFFX + S
            inside_y = OFFY <= y < OFFY + S
            if inside_x and inside_y:
                bg[y, x] = art[y - OFFY, x - OFFX]
                continue
            if inside_y and not inside_x:
                dist = OFFX - x if x < OFFX else x - (OFFX + S - 1)
                actual = art[ay, 0] if x < OFFX else art[ay, -1]
                smooth = left[ay] if x < OFFX else right[ay]
                t = np.clip((dist - 1) / 22.0, 0, 1)
                t = t * t * (3 - 2 * t)
                bg[y, x] = actual * (1 - t) + smooth * t
            elif inside_x and y < OFFY:
                dist = OFFY - y
                actual = art[0, ax]
                smooth = top[ax]
                t = np.clip((dist - 1) / 18.0, 0, 1)
                t = t * t * (3 - 2 * t)
                bg[y, x] = actual * (1 - t) + smooth * t
            elif inside_x and y >= OFFY + S:
                dist = y - (OFFY + S - 1)
                t = np.clip(dist / 16.0, 0, 1)
                t = t * t * (3 - 2 * t)
                bg[y, x] = bottom_side * (1 - t) + sand * t
            else:
                if y < OFFY:
                    bg[y, x] = top[ax] * 0.5 + (left[ay] if x < OFFX else right[ay]) * 0.5
                else:
                    bg[y, x] = sand

    bg_img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8))
    blur = np.array(bg_img.filter(ImageFilter.GaussianBlur(8))).astype(np.float32)
    yy, xx = np.mgrid[0:C, 0:C]
    dx = np.maximum(np.maximum(OFFX - xx, xx - (OFFX + S - 1)), 0).astype(np.float32)
    dyo = np.maximum(np.maximum(OFFY - yy, yy - (OFFY + S - 1)), 0).astype(np.float32)
    dout = np.sqrt(dx * dx + dyo * dyo)
    w = np.clip((dout - 3) / 18.0, 0, 1)
    w = w * w * (3 - 2 * w)
    bg2 = bg * (1 - w[..., None]) + blur * w[..., None]
    bg2[OFFY : OFFY + S, OFFX : OFFX + S] = art

    bottom = OFFY + S
    for y in range(bottom, C):
        t = min(1.0, (y - bottom) / 20.0)
        t = t * t * (3 - 2 * t)
        bg2[y] = bottom_side * (1 - t) + sand * t

    bg2 = np.array(
        Image.fromarray(np.clip(bg2, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
    ).astype(np.float32)
    bg2[OFFY : OFFY + S, OFFX : OFFX + S] = art
    return bg2


def feather(fs=22, ft=18, fb=6):
    yy, xx = np.mgrid[0:S, 0:S]
    dl = xx.astype(np.float32)
    dr = (S - 1 - xx).astype(np.float32)
    dt = yy.astype(np.float32)
    db = (S - 1 - yy).astype(np.float32)
    a = np.minimum(
        np.minimum(np.clip(np.minimum(dl, dr) / fs, 0, 1), np.clip(dt / ft, 0, 1)),
        np.clip(db / fb, 0, 1),
    )
    return a * a * (3 - 2 * a)


def main():
    master = Image.open(MASTER).convert("RGB")
    if master.size != (1024, 1024):
        raise SystemExit(f"unexpected master size {master.size}")
    art_img = master.resize((S, S), Image.LANCZOS)
    art = np.array(art_img).astype(np.float32)

    bg2 = build_background(art)
    bg_img = Image.fromarray(np.clip(bg2, 0, 255).astype(np.uint8))

    alpha = feather()
    fg_art = art_img.convert("RGBA")
    fg_art.putalpha(Image.fromarray((alpha * 255).astype(np.uint8)))
    fg = Image.new("RGBA", (C, C), (0, 0, 0, 0))
    # alpha_composite keeps straight (non-premultiplied) RGB in transparent edges.
    fg.alpha_composite(fg_art, (OFFX, OFFY))

    composed = bg_img.convert("RGBA")
    composed.alpha_composite(fg)
    composed = composed.convert("RGB")

    bg_img.save(os.path.join(OUT, "app_icon_adaptive_bg_432.png"))
    fg.save(os.path.join(OUT, "app_icon_adaptive_fg_432.png"))
    bg_img.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "app_icon_adaptive_bg.png"))
    fg.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "app_icon_adaptive_fg.png"))

    legacy = composed.crop((72, 72, 360, 360)).resize((192, 192), Image.LANCZOS)
    legacy.save(os.path.join(OUT, "app_icon_192.png"))
    composed.save("/tmp/iconwork/final_composed_432.png")
    print(f"placement offx={OFFX} offy={OFFY} size={S} right={OFFX + S} bottom={OFFY + S}")


if __name__ == "__main__":
    main()
