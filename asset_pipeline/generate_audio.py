"""Generate 14 crisp 16-bit PCM .wav SFX and ambient audio files for Ribat Raze."""
import os
import wave
import math
import numpy as np

OUT_DIR = "/workspace/ribat-raze/assets/audio"
os.makedirs(OUT_DIR, exist_ok=True)
SR = 22050
rng = np.random.default_rng(42)

def save_wav(filename, samples, sr=SR):
    samples = np.clip(samples, -1.0, 1.0)
    pcm = (samples * 32767.0).astype(np.int16)
    path = os.path.join(OUT_DIR, filename)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    print(f"Wrote {filename} ({len(pcm)/sr:.2f}s, {os.path.getsize(path)} bytes)")

def lowpass(x, alpha):
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = acc + alpha * (x[i] - acc)
        y[i] = acc
    return y

# 1. ambient_desert_wind.wav (12s seamless loop: gentle filtered desert breeze)
dur = 12.0
n = int(SR * dur)
t = np.linspace(0, dur, n, endpoint=False)
noise = rng.standard_normal(n)
wind = lowpass(lowpass(noise, 0.015), 0.025)
mod = 0.55 + 0.35 * np.sin(2 * np.pi * t / 4.0) + 0.10 * np.sin(2 * np.pi * t / 2.0 + 1.1)
whistle = 0.04 * np.sin(2 * np.pi * (210 + 18 * np.sin(2 * np.pi * t / 6.0)) * t) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 3.0))
amb = (wind / (np.max(np.abs(wind)) + 1e-6)) * 0.28 * mod + whistle
# Crossfade ends for seamless looping
fade = int(SR * 0.5)
ramp = np.linspace(0, 1, fade)
amb[:fade] = amb[:fade] * ramp + amb[-fade:] * (1 - ramp)
amb = amb[:-fade]
save_wav("ambient_desert_wind.wav", amb)

# 2. cannon_fire.wav (punchy low-end boom + transient crack + metallic recoil)
dur = 0.85
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
boom_freq = 145 * np.exp(-t * 9.0) + 38
boom = np.sin(2 * np.pi * np.cumsum(boom_freq) / SR) * np.exp(-t * 5.2) * 0.85
crack = lowpass(rng.standard_normal(len(t)), 0.45) * np.exp(-t * 28.0) * 0.9
tail = lowpass(rng.standard_normal(len(t)), 0.08) * np.exp(-t * 4.5) * 0.55
metal = np.sin(2 * np.pi * 620 * t) * np.exp(-t * 18.0) * 0.12
save_wav("cannon_fire.wav", np.tanh((boom + crack + tail + metal) * 1.4))

# 3. shell_whistle.wav (subtle descending artillery whistle)
dur = 0.55
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
f = np.linspace(980, 620, len(t))
env = np.sin(np.pi * t / dur) ** 0.7
wh = np.sin(2 * np.pi * np.cumsum(f) / SR) * env * 0.18 + lowpass(rng.standard_normal(len(t)), 0.15) * env * 0.06
save_wav("shell_whistle.wav", wh)

# 4. explosion_small.wav
dur = 0.70
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
sub = np.sin(2 * np.pi * np.cumsum(95 * np.exp(-t * 8.0) + 32) / SR) * np.exp(-t * 6.0) * 0.7
blast = lowpass(rng.standard_normal(len(t)), 0.25) * np.exp(-t * 7.5) * 0.85
crackle = rng.standard_normal(len(t)) * (rng.random(len(t)) > 0.92) * np.exp(-t * 9.0) * 0.4
save_wav("explosion_small.wav", np.tanh((sub + blast + crackle) * 1.35))

# 5. explosion_heavy.wav
dur = 1.25
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
sub = np.sin(2 * np.pi * np.cumsum(80 * np.exp(-t * 4.5) + 26) / SR) * np.exp(-t * 3.0) * 0.9
blast = lowpass(rng.standard_normal(len(t)), 0.18) * np.exp(-t * 3.6) * 0.95
debris = lowpass(rng.standard_normal(len(t)), 0.35) * np.exp(-t * 2.5) * 0.35
save_wav("explosion_heavy.wav", np.tanh((sub + blast + debris) * 1.45))

# 6. impact_wood.wav (crisp timber snap & splinter)
dur = 0.36
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
snap = rng.standard_normal(len(t)) * np.exp(-t * 35.0) * 0.85
wood_res = (np.sin(2 * np.pi * 340 * t) + 0.6 * np.sin(2 * np.pi * 590 * t)) * np.exp(-t * 22.0) * 0.35
splinter = lowpass(rng.standard_normal(len(t)), 0.5) * np.exp(-np.abs(t - 0.06) * 32.0) * 0.5
save_wav("impact_wood.wav", np.tanh((snap + wood_res + splinter) * 1.3))

# 7. impact_stone.wav (heavy mudbrick/stone crunch)
dur = 0.42
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
thud = np.sin(2 * np.pi * np.cumsum(110 * np.exp(-t * 16.0) + 45) / SR) * np.exp(-t * 12.0) * 0.75
crunch = lowpass(rng.standard_normal(len(t)), 0.28) * np.exp(-t * 11.0) * 0.75
grit = rng.standard_normal(len(t)) * np.exp(-t * 18.0) * 0.3
save_wav("impact_stone.wav", np.tanh((thud + crunch + grit) * 1.25))

# 8. collapse_rumble.wav (deep tumbling rubble rumble)
dur = 1.10
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
env = np.minimum(1.0, t / 0.12) * np.exp(-t * 2.2)
rumble = lowpass(lowpass(rng.standard_normal(len(t)), 0.06), 0.08)
rumble = (rumble / (np.max(np.abs(rumble)) + 1e-6)) * 0.75 * env
clatter = lowpass(rng.standard_normal(len(t)), 0.35) * (0.5 + 0.5 * np.sin(2 * np.pi * 14 * t)) * env * 0.32
save_wav("collapse_rumble.wav", np.tanh((rumble + clatter) * 1.2))

# 9. fighter_taunt.wav (short stylized gruff vocal bark/jeer)
dur = 0.38
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
pitch = 165 + 45 * np.sin(2 * np.pi * 5.5 * t) - 40 * t
voice = (np.sin(2 * np.pi * np.cumsum(pitch) / SR) + 0.5 * np.sin(4 * np.pi * np.cumsum(pitch) / SR) + 0.25 * np.sin(6 * np.pi * np.cumsum(pitch) / SR))
env = np.sin(np.pi * t / dur) ** 0.6 * (0.65 + 0.35 * np.sin(2 * np.pi * 12 * t))
save_wav("fighter_taunt.wav", lowpass(voice * env * 0.45, 0.35))

# 10. fighter_fall.wav (short startled falling cry)
dur = 0.48
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
pitch = np.linspace(310, 125, len(t))
voice = (np.sin(2 * np.pi * np.cumsum(pitch) / SR) + 0.4 * np.sin(4 * np.pi * np.cumsum(pitch) / SR))
env = np.minimum(1.0, t / 0.04) * np.exp(-t * 3.8)
save_wav("fighter_fall.wav", lowpass(voice * env * 0.48, 0.32))

# 11. ghost_rise.wav (airy ethereal rising whoosh)
dur = 0.85
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
f1 = np.linspace(380, 920, len(t))
f2 = np.linspace(570, 1380, len(t))
env = np.sin(np.pi * t / dur) ** 1.1
tone = (0.55 * np.sin(2 * np.pi * np.cumsum(f1) / SR) + 0.3 * np.sin(2 * np.pi * np.cumsum(f2) / SR)) * env * 0.32
air = lowpass(rng.standard_normal(len(t)), 0.18) * env * 0.16
save_wav("ghost_rise.wav", tone + air)

# 12. ui_click.wav (crisp tactile UI click)
dur = 0.08
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
clk = (np.sin(2 * np.pi * 1100 * t) * 0.5 + np.sin(2 * np.pi * 1850 * t) * 0.3) * np.exp(-t * 55.0)
save_wav("ui_click.wav", clk)

# 13. victory_fanfare.wav (triumphant brass/desert chord arpeggio)
dur = 1.45
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
sig = np.zeros_like(t)
notes = [(0.0, 293.66, 0.45), (0.16, 369.99, 0.45), (0.32, 440.0, 0.55), (0.50, 587.33, 0.90)]
for start, freq, ndur in notes:
    mask = (t >= start) & (t < start + ndur)
    lt = t[mask] - start
    env = np.minimum(1.0, lt / 0.03) * np.exp(-lt * 2.4)
    brass = np.sin(2 * np.pi * freq * lt) + 0.45 * np.sin(4 * np.pi * freq * lt) + 0.2 * np.sin(6 * np.pi * freq * lt)
    sig[mask] += brass * env * 0.24
save_wav("victory_fanfare.wav", np.tanh(sig * 1.1))

# 14. defeat_sting.wav (low dramatic descending sting)
dur = 1.10
t = np.linspace(0, dur, int(SR * dur), endpoint=False)
sig = np.zeros_like(t)
for start, freq, ndur in [(0.0, 220.0, 0.45), (0.32, 185.0, 0.45), (0.60, 146.83, 0.50)]:
    mask = (t >= start) & (t < start + ndur)
    lt = t[mask] - start
    env = np.minimum(1.0, lt / 0.03) * np.exp(-lt * 3.0)
    sig[mask] += (np.sin(2 * np.pi * freq * lt) + 0.4 * np.sin(4 * np.pi * freq * lt)) * env * 0.30
save_wav("defeat_sting.wav", np.tanh(sig * 1.1))

print("ALL 14 AUDIO FILES GENERATED!")
