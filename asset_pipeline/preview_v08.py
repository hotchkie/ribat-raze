#!/usr/bin/env python3
from PIL import Image, ImageDraw, ImageFont
import os

UI = "/workspace/ribat-raze/assets/ui"
OUT = "/workspace/ribat-raze/assets/previews/v08_splash_and_loading_preview.png"

def load(name):
    return Image.open(os.path.join(UI, name)).convert("RGBA")

W, H = 1080, 1920

def frame_intact():
    return load("splash_ribat_intact.png")

def paste_c(base, sprite, cx, cy, scale=1.0, rot=0.0):
    sp = sprite
    if scale != 1.0:
        sp = sp.resize((max(1, int(sp.width*scale)), max(1, int(sp.height*scale))), Image.LANCZOS)
    if rot:
        sp = sp.rotate(rot, expand=True, resample=Image.BICUBIC)
    base.alpha_composite(sp, (int(cx - sp.width/2), int(cy - sp.height/2)))

def frame_impact():
    base = load("splash_ribat_blasted.png")
    paste_c(base, load("splash_fireball.png"), 700, 620, 1.15)
    paste_c(base, load("splash_fighter_1.png"), 250, 420, 0.95, -18)
    paste_c(base, load("splash_fighter_2.png"), 220, 980, 0.9, 12)
    paste_c(base, load("splash_fighter_3.png"), 860, 900, 1.0, 16)
    paste_c(base, load("splash_scimitar.png"), 180, 250, 0.9, -30)
    for i, (x, y, s) in enumerate([(430, 360, 0.9), (560, 300, 0.7), (820, 480, 1.0), (480, 780, 0.8), (900, 700, 0.75), (340, 700, 0.85)]):
        paste_c(base, load(f"splash_brick_{(i%3)+1}.png"), x, y, s, i*25)
    return base

def frame_hero():
    base = frame_impact()
    logo = load("ribat_raze_logo.png")
    paste_c(base, logo, 540, 1450, 0.82)
    return base

frames = [frame_intact(), frame_impact(), frame_hero()]
loads = [load("loading_screen_1.png"), load("loading_screen_2.png"), load("loading_screen_3.png")]

thumb_w, thumb_h = 360, 640
gap = 18
canvas = Image.new("RGB", (thumb_w*3 + gap*4, thumb_h*2 + gap*3 + 70), (18, 22, 32))
draw = ImageDraw.Draw(canvas)
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)
except Exception:
    font = ImageFont.load_default()

labels_top = ["1  INTACT RIBAT", "2  IMPACT + FLYING FIGHTERS", "3  RIBAT RAZE HERO"]
labels_bot = ["LOADING 1  PARAPET", "LOADING 2  SIEGE CANNON", "LOADING 3  BOSS CITADEL"]

for i, fr in enumerate(frames):
    th = fr.convert("RGB").resize((thumb_w, thumb_h), Image.LANCZOS)
    x = gap + i*(thumb_w+gap)
    y = gap + 32
    canvas.paste(th, (x, y))
    draw.text((x, 6), labels_top[i], fill=(255, 226, 140), font=font)

for i, fr in enumerate(loads):
    th = fr.convert("RGB").resize((thumb_w, thumb_h), Image.LANCZOS)
    x = gap + i*(thumb_w+gap)
    y = gap*2 + 32 + thumb_h + 32
    canvas.paste(th, (x, y))
    draw.text((x, gap + 32 + thumb_h + 6), labels_bot[i], fill=(255, 226, 140), font=font)

canvas.save(OUT)
print("preview", canvas.size)
