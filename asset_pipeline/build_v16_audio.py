#!/usr/bin/env python3
"""
Ribat Raid v0.15.0 — Studio-Grade Audio Overhaul Pipeline
Generates:
  1. music_home_arabic.ogg    (40s seamless loop, 96 BPM, D Hijaz maqam, FluidSynth FluidR3_GM)
  2. music_battle_arabic.ogg  (37.5s seamless loop, 128 BPM, D Hijaz siege battle, FluidSynth FluidR3_GM)
  3. victory_fanfare.ogg      (Arabic oud/brass/percussion victory flourish)
  4. defeat_sting.ogg         (Arabic oud/war-drum defeat cadence)
  5. ambient_desert_wind.ogg  (26s seamless loop: gentle desert wind gusts + swirling sand/dust hiss)
  6. Multi-variant SFX pools  (3-4 distinct variations each, replacing cheesy ghost_rise.wav)
"""

import os
import math
import wave
import struct
import shutil
import tempfile
import subprocess
import numpy as np

AUDIO_DIR = "/workspace/ribat-raze/assets/audio"
SF2_PATH = "/usr/share/sounds/sf2/FluidR3_GM.sf2"
SR_SFX = 24000
SR_MUS = 44100

os.makedirs(AUDIO_DIR, exist_ok=True)


# ==============================================================================
# PURE-PYTHON STANDARD MIDI FILE (SMF Type 1) WRITER
# ==============================================================================
def _vlq(val: int) -> bytes:
    buf = [val & 0x7F]
    val >>= 7
    while val:
        buf.append((val & 0x7F) | 0x80)
        val >>= 7
    buf.reverse()
    return bytes(buf)


class MidiBuilder:
    def __init__(self, bpm: float = 100.0, ppq: int = 480):
        self.bpm = bpm
        self.ppq = ppq
        self.tracks: list[list[tuple[int, bytes]]] = []

    def new_track(self) -> int:
        idx = len(self.tracks)
        self.tracks.append([])
        return idx

    def program_change(self, track: int, channel: int, program: int, tick: int = 0):
        self.tracks[track].append((tick, bytes([0xC0 | (channel & 0x0F), program & 0x7F])))

    def cc(self, track: int, channel: int, controller: int, value: int, tick: int = 0):
        self.tracks[track].append((tick, bytes([0xB0 | (channel & 0x0F), controller & 0x7F, value & 0x7F])))

    def note(self, track: int, channel: int, pitch: int, vel: int, start_beat: float, dur_beat: float):
        t0 = max(0, int(round(start_beat * self.ppq)))
        t1 = max(t0 + 1, int(round((start_beat + dur_beat) * self.ppq)))
        vel = max(1, min(127, int(vel)))
        pitch = max(0, min(127, int(pitch)))
        self.tracks[track].append((t0, bytes([0x90 | (channel & 0x0F), pitch, vel])))
        self.tracks[track].append((t1, bytes([0x80 | (channel & 0x0F), pitch, 0])))

    def write(self, path: str):
        # Tempo track
        tempo_us = int(round(60_000_000.0 / self.bpm))
        tempo_track = [
            (0, bytes([0xFF, 0x51, 0x03, (tempo_us >> 16) & 0xFF, (tempo_us >> 8) & 0xFF, tempo_us & 0xFF])),
            (0, bytes([0xFF, 0x58, 0x04, 4, 2, 24, 8])),  # 4/4 time
        ]
        all_tracks = [tempo_track] + self.tracks

        chunks = []
        # Header chunk: format 1, num tracks, ppq
        chunks.append(b"MThd" + struct.pack(">IHHH", 6, 1, len(all_tracks), self.ppq))

        for tr in all_tracks:
            # Stable sort by tick; note-offs before note-ons at same tick
            def _sort_key(ev):
                tick, data = ev
                is_note_on = (data[0] & 0xF0) == 0x90
                return (tick, 1 if is_note_on else 0)

            events = sorted(tr, key=_sort_key)
            body = bytearray()
            last_tick = 0
            for tick, data in events:
                delta = max(0, tick - last_tick)
                body.extend(_vlq(delta))
                body.extend(data)
                last_tick = tick
            # End of track
            body.extend(_vlq(0))
            body.extend(b"\xFF\x2F\x00")
            chunks.append(b"MTrk" + struct.pack(">I", len(body)) + bytes(body))

        with open(path, "wb") as f:
            for c in chunks:
                f.write(c)


def render_midi_to_wav(mid_path: str, wav_path: str, gain: float = 0.7):
    cmd = [
        "fluidsynth", "-ni", "-g", str(gain),
        "-r", str(SR_MUS), "-T", "wav",
        "-F", wav_path, SF2_PATH, mid_path,
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def make_seamless_loop_ogg(raw_wav: str, out_ogg: str, loop_sec: float, tail_xfade_sec: float = 2.0, af_chain: str = ""):
    """
    FluidSynth renders the full loop plus release tail beyond loop_sec.
    We take [0 : loop_sec] and seamlessly fold the release tail [loop_sec : loop_sec + tail_xfade_sec]
    back into [0 : tail_xfade_sec] so reverb/sustained notes wrap around with ZERO click or gap!
    """
    with tempfile.TemporaryDirectory() as td:
        proc_wav = os.path.join(td, "proc.wav")
        # Apply warm mastering filter chain first (preserves tail!)
        cmd = ["ffmpeg", "-y", "-i", raw_wav]
        if af_chain:
            cmd += ["-af", af_chain]
        cmd += ["-ar", str(SR_MUS), "-ac", "2", "-c:a", "pcm_s16le", proc_wav]
        subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

        # Read stereo PCM
        with wave.open(proc_wav, "rb") as wf:
            n_ch = wf.getnchannels()
            sr = wf.getframerate()
            raw = np.frombuffer(wf.readframes(wf.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
            data = raw.reshape(-1, n_ch)

        loop_n = int(round(loop_sec * sr))
        xfade_n = int(round(tail_xfade_sec * sr))

        if len(data) < loop_n:
            pad = np.zeros((loop_n - len(data), n_ch), dtype=np.float32)
            data = np.vstack([data, pad])

        body = data[:loop_n].copy()
        avail_tail = min(xfade_n, len(data) - loop_n)
        if avail_tail > 100:
            tail = data[loop_n : loop_n + avail_tail].copy()
            # Smooth fade-out on tail so it decays naturally into bar 1
            fade_out = np.linspace(1.0, 0.0, avail_tail, dtype=np.float32)[:, None] ** 1.4
            body[:avail_tail] += tail * fade_out

        # Tiny 10ms boundary de-click safety blend
        edge = min(441, loop_n // 20)
        ramp = np.linspace(0.0, 1.0, edge, dtype=np.float32)[:, None]
        body[:edge] = body[:edge] * ramp + body[-edge:] * (1.0 - ramp)

        # Soft peak limiter to -1.5 dBFS
        peak = float(np.max(np.abs(body))) + 1e-9
        target = 0.84
        if peak > target:
            body = np.tanh(body * (target / peak) * 1.15) * (target / np.tanh(1.15))
        elif peak < 0.55:
            body *= (0.72 / peak)

        loop_wav = os.path.join(td, "loop.wav")
        pcm = np.clip(body * 32767.0, -32768, 32767).astype(np.int16)
        with wave.open(loop_wav, "wb") as wf:
            wf.setnchannels(n_ch)
            wf.setsampwidth(2)
            wf.setframerate(sr)
            wf.writeframes(pcm.tobytes())

        subprocess.run(
            ["ffmpeg", "-y", "-i", loop_wav, "-c:a", "libvorbis", "-q:a", "5", out_ogg],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )


def encode_oneshot_ogg(raw_wav: str, out_ogg: str, max_sec: float, af_chain: str = ""):
    cmd = ["ffmpeg", "-y", "-i", raw_wav]
    filt = f"atrim=0:{max_sec},afade=t=out:st={max_sec-0.25}:d=0.25"
    if af_chain:
        filt = af_chain + "," + filt
    cmd += ["-af", filt, "-ar", str(SR_MUS), "-ac", "2", "-c:a", "libvorbis", "-q:a", "5", out_ogg]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


# ==============================================================================
# 1. TRACK 1: HOMEPAGE & ALL TABS — LIGHT, WARM ARABIC TUNE (D Hijaz, 96 BPM, 40s)
# ==============================================================================
def build_home_music():
    bpm = 96.0
    bars = 16
    loop_sec = bars * 4.0 * 60.0 / bpm  # 40.0 seconds exact
    m = MidiBuilder(bpm=bpm)

    # Tracks
    t_oud = m.new_track()      # Ch 0: Acoustic Nylon Guitar (Oud)
    t_qanun = m.new_track()    # Ch 1: Koto / Harp (Qanun pluck accompaniment)
    t_ney = m.new_track()      # Ch 2: Pan Flute (Breathy Ney)
    t_str = m.new_track()      # Ch 3: Warm String Ensemble pad
    t_bass = m.new_track()     # Ch 4: Acoustic Bass
    t_perc = m.new_track()     # Ch 9: Light Darbuka & Riq

    m.program_change(t_oud, 0, 24)    # Nylon Guitar
    m.cc(t_oud, 0, 7, 108)
    m.cc(t_oud, 0, 10, 56)            # Slightly left
    m.cc(t_oud, 0, 91, 58)            # Reverb

    m.program_change(t_qanun, 1, 107) # Koto (Qanun-like bright pluck)
    m.cc(t_qanun, 1, 7, 74)
    m.cc(t_qanun, 1, 10, 78)          # Slightly right
    m.cc(t_qanun, 1, 91, 64)

    m.program_change(t_ney, 2, 75)    # Pan Flute (breathy Ney)
    m.cc(t_ney, 2, 7, 88)
    m.cc(t_ney, 2, 10, 68)
    m.cc(t_ney, 2, 91, 78)

    m.program_change(t_str, 3, 48)    # String Ensemble 1
    m.cc(t_str, 3, 7, 62)
    m.cc(t_str, 3, 91, 72)

    m.program_change(t_bass, 4, 32)   # Acoustic Bass
    m.cc(t_bass, 4, 7, 82)

    m.cc(t_perc, 9, 7, 84)
    m.cc(t_perc, 9, 91, 35)

    # D Hijaz MIDI notes: D4=62, Eb4=63, F#4=66, G4=67, A4=69, Bb4=70, C5=72, D5=74
    # Chord progression per 4-bar phrase:
    # Bars 0-3 (A):  D  | Eb | D  | A7->D
    # Bars 4-7 (A'): D  | Gm | Eb | D
    # Bars 8-11 (B): Gm | F#dim/D | Eb | A
    # Bars 12-15(A''): D | Eb | Gm/A | D
    bar_roots = [
        50, 51, 50, 45,   # D3, Eb3, D3, A2
        50, 43, 51, 50,   # D3, G2, Eb3, D3
        43, 43, 51, 45,   # G2, G2, Eb3, A2
        50, 51, 45, 50,   # D3, Eb3, A2, D3
    ]
    bar_chords = [
        [62, 66, 69], [63, 67, 70], [62, 66, 69], [57, 62, 66],
        [62, 66, 69], [55, 62, 67], [63, 67, 70], [62, 66, 69],
        [55, 62, 67], [55, 62, 70], [63, 67, 70], [57, 61, 69],
        [62, 66, 69], [63, 67, 70], [57, 63, 67], [62, 66, 69],
    ]

    # Warm string drone/pads & bass + qanun arpeggios + light Maqsum percussion
    for b in range(bars):
        b0 = b * 4.0
        root = bar_roots[b]
        ch = bar_chords[b]

        # String pad (soft, warm)
        m.note(t_str, 3, root, 44, b0, 3.85)
        m.note(t_str, 3, ch[2], 38, b0, 3.85)

        # Acoustic bass (gentle pulse: beat 0, 1.5, 2.5)
        m.note(t_bass, 4, root - 12, 76, b0 + 0.0, 1.3)
        m.note(t_bass, 4, root - 5,  64, b0 + 1.5, 0.9)
        m.note(t_bass, 4, root - 12, 70, b0 + 2.5, 1.2)

        # Qanun plucked arpeggio pattern (light, shimmering)
        arp = [ch[0], ch[1], ch[2], ch[1], ch[0] + 12, ch[2], ch[1], ch[0]]
        for step, note_p in enumerate(arp):
            vel = 54 if step % 2 == 0 else 44
            m.note(t_qanun, 1, note_p, vel, b0 + step * 0.5, 0.42)

        # Light Maqsum Darbuka + Riq rhythm (D - T - - T D - T - - -)
        # 64=Low Conga (Dum), 62=Mute High Conga (Tek), 60=High Bongo (Ka), 54=Tambourine (Riq), 70=Maracas
        m.note(t_perc, 9, 64, 78, b0 + 0.0, 0.25)   # Dum
        m.note(t_perc, 9, 62, 64, b0 + 0.5, 0.20)   # Tek
        m.note(t_perc, 9, 60, 44, b0 + 1.0, 0.15)   # ka
        m.note(t_perc, 9, 62, 66, b0 + 1.5, 0.20)   # Tek
        m.note(t_perc, 9, 64, 74, b0 + 2.0, 0.25)   # Dum
        m.note(t_perc, 9, 60, 42, b0 + 2.5, 0.15)   # ka
        m.note(t_perc, 9, 62, 68, b0 + 3.0, 0.20)   # Tek
        if b % 2 == 1:
            m.note(t_perc, 9, 60, 50, b0 + 3.5, 0.15)
            m.note(t_perc, 9, 62, 54, b0 + 3.75, 0.15)
        # Soft Riq shimmer on offbeats
        for q in (0.5, 1.5, 2.5, 3.5):
            m.note(t_perc, 9, 54, 34, b0 + q, 0.15)
        for s in range(8):
            m.note(t_perc, 9, 70, 26 if s % 2 == 0 else 20, b0 + s * 0.5, 0.1)

    # Expressive Oud Melody (D Hijaz — memorable, relaxed, warm)
    # Format: (start_beat, pitch, dur, vel)
    oud_melody = [
        # Phrase A (bars 0-3)
        (0.0, 62, 0.75, 88), (0.75, 66, 0.25, 82), (1.0, 67, 0.5, 90), (1.5, 69, 1.0, 94),
        (2.5, 67, 0.5, 84), (3.0, 66, 0.5, 82), (3.5, 63, 0.5, 80),
        (4.0, 63, 1.0, 88), (5.0, 66, 0.5, 84), (5.5, 67, 0.5, 86), (6.0, 66, 0.75, 84), (6.75, 63, 0.25, 78), (7.0, 62, 1.0, 88),
        (8.0, 62, 0.5, 86), (8.5, 63, 0.5, 82), (9.0, 66, 0.5, 88), (9.5, 67, 0.5, 90),
        (10.0, 69, 0.75, 94), (10.75, 70, 0.25, 88), (11.0, 69, 0.5, 86), (11.5, 67, 0.5, 84),
        (12.0, 66, 1.0, 86), (13.0, 63, 0.5, 82), (13.5, 62, 1.5, 90), (15.5, 66, 0.5, 78),

        # Phrase A' (bars 4-7)
        (16.0, 69, 0.75, 92), (16.75, 70, 0.25, 86), (17.0, 72, 0.5, 92), (17.5, 74, 1.0, 96),
        (18.5, 72, 0.5, 86), (19.0, 70, 0.5, 84), (19.5, 69, 0.5, 84),
        (20.0, 67, 1.0, 90), (21.0, 69, 0.5, 86), (21.5, 70, 0.5, 88), (22.0, 69, 0.75, 86), (22.75, 67, 0.25, 82), (23.0, 66, 1.0, 86),
        (24.0, 63, 0.75, 86), (24.75, 66, 0.25, 84), (25.0, 67, 1.0, 88), (26.0, 66, 0.5, 84), (26.5, 63, 0.5, 82),
        (27.0, 62, 1.0, 88), (28.0, 62, 1.5, 88), (30.0, 66, 0.5, 82), (30.5, 67, 0.5, 84), (31.0, 69, 1.0, 88),

        # Phrase B (bars 8-11 — soaring Hijaz bridge)
        (32.0, 70, 1.0, 92), (33.0, 69, 0.5, 86), (33.5, 67, 0.5, 88), (34.0, 70, 0.75, 90), (34.75, 72, 0.25, 86), (35.0, 70, 1.0, 88),
        (36.0, 69, 1.0, 90), (37.0, 67, 0.5, 86), (37.5, 66, 0.5, 86), (38.0, 67, 1.0, 88), (39.0, 69, 1.0, 86),
        (40.0, 70, 0.75, 90), (40.75, 69, 0.25, 84), (41.0, 67, 0.5, 86), (41.5, 66, 0.5, 84), (42.0, 63, 1.0, 86), (43.0, 66, 1.0, 84),
        (44.0, 69, 1.5, 92), (45.5, 67, 0.5, 84), (46.0, 66, 1.0, 84), (47.0, 63, 0.5, 80), (47.5, 62, 0.5, 82),

        # Phrase A'' (bars 12-15 — warm resolution back to bar 1)
        (48.0, 62, 0.75, 90), (48.75, 66, 0.25, 84), (49.0, 67, 0.5, 90), (49.5, 69, 1.0, 94),
        (50.5, 67, 0.5, 84), (51.0, 66, 0.5, 84), (51.5, 63, 0.5, 80),
        (52.0, 63, 1.0, 88), (53.0, 67, 0.5, 86), (53.5, 66, 0.5, 84), (54.0, 63, 0.75, 82), (54.75, 62, 0.25, 80), (55.0, 62, 1.0, 86),
        (56.0, 66, 0.5, 86), (56.5, 67, 0.5, 88), (57.0, 69, 0.75, 90), (57.75, 67, 0.25, 84), (58.0, 66, 0.5, 84), (58.5, 63, 0.5, 80),
        (59.0, 62, 1.0, 88), (60.0, 62, 2.5, 90), (63.0, 63, 0.5, 76), (63.5, 62, 0.5, 80),
    ]
    for st, p, dur, vel in oud_melody:
        m.note(t_oud, 0, p, vel, st, dur * 0.94)

    # Breathy Ney Flute counter-melody (enters gently in bars 4-15)
    ney_phrases = [
        (16.0, 74, 1.8, 72), (18.0, 72, 0.9, 68), (19.0, 70, 0.9, 66),
        (20.0, 69, 2.0, 70), (22.5, 67, 1.2, 66),
        (24.0, 66, 1.8, 68), (26.0, 63, 1.0, 64), (27.0, 62, 2.5, 70),
        (32.0, 74, 1.5, 74), (33.5, 72, 0.5, 70), (34.0, 70, 1.8, 72),
        (36.0, 69, 1.8, 70), (38.0, 70, 1.0, 68), (39.0, 72, 1.0, 72),
        (40.0, 74, 1.8, 76), (42.0, 70, 1.0, 70), (43.0, 69, 1.0, 68),
        (44.0, 69, 2.8, 72),
        (52.0, 70, 1.6, 68), (54.0, 69, 1.8, 68),
        (56.0, 67, 1.0, 66), (57.0, 66, 1.0, 66), (58.0, 63, 1.0, 64), (59.0, 62, 3.2, 70),
    ]
    for st, p, dur, vel in ney_phrases:
        m.note(t_ney, 2, p, vel, st, dur)

    with tempfile.TemporaryDirectory() as td:
        mid = os.path.join(td, "home.mid")
        wav = os.path.join(td, "home.wav")
        m.write(mid)
        render_midi_to_wav(mid, wav, gain=0.72)
        out_ogg = os.path.join(AUDIO_DIR, "music_home_arabic.ogg")
        af = "highpass=f=38,equalizer=f=240:t=q:w=1.2:g=1.8,equalizer=f=3200:t=q:w=1.4:g=1.2,aecho=0.8:0.86:42|68:0.22|0.16"
        make_seamless_loop_ogg(wav, out_ogg, loop_sec=loop_sec, tail_xfade_sec=2.0, af_chain=af)
        print(f"Built {out_ogg} ({loop_sec:.2f}s seamless loop)")


# ==============================================================================
# 2. TRACK 2: GAMEPLAY / SIEGE BATTLE — INTENSE ARABIC BATTLE THEME (D Hijaz, 128 BPM, 37.5s)
# ==============================================================================
def build_battle_music():
    bpm = 128.0
    bars = 20
    loop_sec = bars * 4.0 * 60.0 / bpm  # 37.5 seconds exact
    m = MidiBuilder(bpm=bpm)

    t_oud = m.new_track()     # Ch 0: Driving Oud / Nylon Guitar ostinato
    t_sitar = m.new_track()   # Ch 1: Sharp Sitar/Pluck rhythmic accent
    t_str = m.new_track()     # Ch 2: Dramatic Arabic Strings (melody & staccato hits)
    t_horn = m.new_track()    # Ch 3: French Horn + Ney dramatic swells
    t_timp = m.new_track()    # Ch 4: Timpani + War Bass
    t_perc = m.new_track()    # Ch 9: Intense Siege Darbuka + War Drums

    m.program_change(t_oud, 0, 24)    # Nylon Guitar
    m.cc(t_oud, 0, 7, 108)
    m.cc(t_oud, 0, 10, 52)
    m.cc(t_oud, 0, 91, 45)

    m.program_change(t_sitar, 1, 104) # Sitar accent
    m.cc(t_sitar, 1, 7, 68)
    m.cc(t_sitar, 1, 10, 78)
    m.cc(t_sitar, 1, 91, 50)

    m.program_change(t_str, 2, 48)    # String Ensemble 1
    m.cc(t_str, 2, 7, 98)
    m.cc(t_str, 2, 91, 62)

    m.program_change(t_horn, 3, 60)   # French Horn
    m.cc(t_horn, 3, 7, 86)
    m.cc(t_horn, 3, 10, 60)
    m.cc(t_horn, 3, 91, 68)

    m.program_change(t_timp, 4, 47)   # Timpani
    m.cc(t_timp, 4, 7, 104)
    m.cc(t_timp, 4, 91, 40)

    m.cc(t_perc, 9, 7, 112)
    m.cc(t_perc, 9, 91, 32)

    # 20 bars:
    # 0-3:   Urgent Siege Intro & Oud Ostinato (D - D - Eb - D)
    # 4-11:  Main Battle Theme (D | Eb | D | A | Gm | Eb | A | D)
    # 12-15: Climax Assault (Eb | F#dim/D | Gm | A)
    # 16-19: Relentless Finale & Turnaround (D | Eb | Gm/A | D)
    roots = [
        50, 50, 51, 50,
        50, 51, 50, 45,
        43, 51, 45, 50,
        51, 50, 43, 45,
        50, 51, 45, 50,
    ]

    for b in range(bars):
        b0 = b * 4.0
        r = roots[b]
        intense = b >= 4

        # Driving Oud Ostinato (8th-note Arabic galloping pulse)
        ost = [r + 12, r + 12, r + 13, r + 16, r + 17, r + 16, r + 13, r + 12] if r == 50 else [
            r + 12, r + 12, r + 15, r + 19, r + 15, r + 12, r + 15, r + 12
        ]
        for i, npitch in enumerate(ost):
            vel = 96 if i in (0, 3, 6) else 76
            m.note(t_oud, 0, npitch, vel, b0 + i * 0.5, 0.40)
            if intense and i in (0, 3, 6):
                m.note(t_sitar, 1, npitch, 70, b0 + i * 0.5, 0.36)

        # Timpani war pulse
        m.note(t_timp, 4, r - 12, 102, b0 + 0.0, 0.45)
        m.note(t_timp, 4, r - 12, 84,  b0 + 1.5, 0.40)
        m.note(t_timp, 4, r - 12, 96,  b0 + 2.0, 0.45)
        if b % 2 == 1:
            m.note(t_timp, 4, r - 5, 92, b0 + 3.0, 0.40)
            m.note(t_timp, 4, r - 12, 96, b0 + 3.5, 0.40)

        # Intense Siege Percussion:
        # 35=Acoustic Bass Drum (Deep war frame drum), 41/43=Low Tom, 64=Low Conga (Dum), 62=High Conga (Tek), 60=High Bongo (Ka), 54=Tambourine
        # Driving Ayoub / Saidi siege rhythm
        m.note(t_perc, 9, 35, 112, b0 + 0.0, 0.25)
        m.note(t_perc, 9, 64, 102, b0 + 0.0, 0.25)
        m.note(t_perc, 9, 62, 84,  b0 + 0.5, 0.18)
        m.note(t_perc, 9, 60, 70,  b0 + 0.75, 0.15)
        m.note(t_perc, 9, 41, 94,  b0 + 1.0, 0.25)
        m.note(t_perc, 9, 62, 88,  b0 + 1.5, 0.18)
        m.note(t_perc, 9, 35, 106, b0 + 2.0, 0.25)
        m.note(t_perc, 9, 64, 98,  b0 + 2.0, 0.25)
        m.note(t_perc, 9, 60, 74,  b0 + 2.5, 0.15)
        m.note(t_perc, 9, 62, 92,  b0 + 3.0, 0.18)
        m.note(t_perc, 9, 43, 86,  b0 + 3.5, 0.18)
        if b in (3, 7, 11, 15, 19):
            # Fast darbuka fill at phrase end
            for k, dp in enumerate((62, 60, 62, 64)):
                m.note(t_perc, 9, dp, 88 + k * 4, b0 + 3.0 + k * 0.25, 0.15)
        if b in (4, 12, 16):
            m.note(t_perc, 9, 49, 82, b0 + 0.0, 1.5)  # Crash cymbal hit on battle sections
        for s in range(8):
            m.note(t_perc, 9, 54, 48 if s % 2 == 0 else 36, b0 + s * 0.5, 0.12)

    # Dramatic Arabic Strings Battle Theme (bars 4-19)
    str_melody = [
        # Bars 4-7
        (16.0, 62, 0.5, 102), (16.5, 66, 0.5, 100), (17.0, 69, 1.0, 108), (18.0, 70, 0.5, 104), (18.5, 69, 0.5, 100), (19.0, 67, 1.0, 102),
        (20.0, 63, 1.0, 104), (21.0, 67, 0.5, 100), (21.5, 66, 0.5, 100), (22.0, 63, 1.0, 98), (23.0, 62, 1.0, 104),
        (24.0, 62, 0.5, 102), (24.5, 63, 0.5, 100), (25.0, 66, 0.5, 104), (25.5, 67, 0.5, 106), (26.0, 69, 1.0, 110), (27.0, 70, 1.0, 106),
        (28.0, 69, 1.5, 108), (29.5, 67, 0.5, 100), (30.0, 66, 1.0, 102), (31.0, 63, 1.0, 98),

        # Bars 8-11
        (32.0, 67, 1.0, 106), (33.0, 70, 0.5, 104), (33.5, 72, 0.5, 108), (34.0, 74, 1.5, 114), (35.5, 72, 0.5, 106),
        (36.0, 70, 1.0, 108), (37.0, 69, 0.5, 104), (37.5, 67, 0.5, 102), (38.0, 66, 1.0, 104), (39.0, 63, 1.0, 100),
        (40.0, 69, 1.5, 110), (41.5, 67, 0.5, 102), (42.0, 66, 1.0, 104), (43.0, 67, 1.0, 106),
        (44.0, 62, 2.5, 110), (46.5, 63, 0.5, 98), (47.0, 66, 1.0, 104),

        # Bars 12-15 (Climax assault)
        (48.0, 75, 1.0, 114), (49.0, 74, 0.5, 110), (49.5, 72, 0.5, 108), (50.0, 70, 1.0, 110), (51.0, 67, 1.0, 106),
        (52.0, 74, 1.0, 114), (53.0, 72, 0.5, 110), (53.5, 70, 0.5, 108), (54.0, 69, 1.0, 110), (55.0, 66, 1.0, 106),
        (56.0, 70, 1.0, 112), (57.0, 72, 0.5, 110), (57.5, 74, 0.5, 114), (58.0, 75, 1.0, 116), (59.0, 74, 1.0, 112),
        (60.0, 69, 2.0, 114), (62.0, 70, 1.0, 108), (63.0, 69, 1.0, 108),

        # Bars 16-19 (Relentless finale)
        (64.0, 74, 0.75, 114), (64.75, 72, 0.25, 108), (65.0, 70, 0.5, 108), (65.5, 69, 0.5, 106), (66.0, 67, 1.0, 108), (67.0, 66, 1.0, 106),
        (68.0, 63, 1.0, 106), (69.0, 66, 0.5, 104), (69.5, 67, 0.5, 106), (70.0, 69, 1.0, 110), (71.0, 67, 1.0, 106),
        (72.0, 66, 1.0, 106), (73.0, 63, 0.5, 102), (73.5, 62, 0.5, 102), (74.0, 63, 1.0, 104), (75.0, 66, 1.0, 106),
        (76.0, 62, 3.0, 112),
    ]
    for st, p, dur, vel in str_melody:
        m.note(t_str, 2, p, vel, st, dur * 0.95)
        # Octave doubling for epic siege weight during climax
        if st >= 48.0:
            m.note(t_str, 2, p - 12, int(vel * 0.8), st, dur * 0.95)

    # French Horn heroic battle swells
    horn_hits = [
        (0.0, 50, 3.5, 78), (8.0, 51, 3.5, 82), (12.0, 50, 3.5, 84),
        (16.0, 62, 2.0, 92), (20.0, 63, 2.0, 90), (28.0, 57, 3.5, 92),
        (32.0, 55, 3.5, 94), (36.0, 63, 3.5, 94), (44.0, 62, 3.5, 98),
        (48.0, 63, 3.5, 102), (52.0, 62, 3.5, 102), (56.0, 55, 3.5, 104), (60.0, 57, 3.5, 106),
        (64.0, 62, 3.5, 104), (68.0, 63, 3.5, 100), (72.0, 57, 3.5, 102), (76.0, 62, 3.5, 106),
    ]
    for st, p, dur, vel in horn_hits:
        m.note(t_horn, 3, p, vel, st, dur)

    with tempfile.TemporaryDirectory() as td:
        mid = os.path.join(td, "battle.mid")
        wav = os.path.join(td, "battle.wav")
        m.write(mid)
        render_midi_to_wav(mid, wav, gain=0.75)
        out_ogg = os.path.join(AUDIO_DIR, "music_battle_arabic.ogg")
        af = "highpass=f=36,equalizer=f=110:t=q:w=1.2:g=2.4,equalizer=f=2800:t=q:w=1.3:g=1.8,aecho=0.8:0.84:36|58:0.20|0.14"
        make_seamless_loop_ogg(wav, out_ogg, loop_sec=loop_sec, tail_xfade_sec=1.875, af_chain=af)
        print(f"Built {out_ogg} ({loop_sec:.2f}s seamless loop)")


# ==============================================================================
# 3. VICTORY FANFARE & DEFEAT STING (Authentic Arabic Oud + Brass + Percussion)
# ==============================================================================
def build_stingers():
    # Victory fanfare (~2.6s)
    mv = MidiBuilder(bpm=126.0)
    t0 = mv.new_track(); mv.program_change(t0, 0, 24)  # Oud
    t1 = mv.new_track(); mv.program_change(t1, 1, 61)  # Brass Section
    t2 = mv.new_track(); mv.program_change(t2, 2, 47)  # Timpani
    t3 = mv.new_track()                                 # Percussion

    # Rising D Hijaz flourish -> triumphant D major chord!
    for st, p, d in [(0.0, 62, 0.35), (0.35, 66, 0.35), (0.7, 69, 0.35), (1.05, 70, 0.35), (1.4, 74, 2.2)]:
        mv.note(t0, 0, p, 112, st, d)
    for p in (62, 66, 69, 74):
        mv.note(t1, 1, p, 102, 1.4, 2.2)
    mv.note(t2, 2, 50, 115, 0.0, 0.5)
    mv.note(t2, 2, 57, 105, 0.7, 0.5)
    mv.note(t2, 2, 50, 122, 1.4, 1.5)
    mv.note(t3, 9, 49, 104, 1.4, 1.8)  # Crash cymbal
    mv.note(t3, 9, 64, 108, 0.0, 0.3)
    mv.note(t3, 9, 62, 95, 0.35, 0.25)
    mv.note(t3, 9, 64, 115, 1.4, 0.4)

    # Defeat sting (~2.3s)
    md = MidiBuilder(bpm=96.0)
    d0 = md.new_track(); md.program_change(d0, 0, 24)  # Oud
    d1 = md.new_track(); md.program_change(d1, 1, 60)  # French Horn
    d2 = md.new_track(); md.program_change(d2, 2, 47)  # Timpani

    for st, p, d in [(0.0, 67, 0.5), (0.5, 66, 0.5), (1.0, 63, 0.6), (1.6, 62, 1.8)]:
        md.note(d0, 0, p, 104, st, d)
    md.note(d1, 1, 51, 96, 1.0, 0.6)
    md.note(d1, 1, 50, 100, 1.6, 1.8)
    md.note(d1, 1, 57, 86, 1.6, 1.8)
    md.note(d2, 2, 51, 106, 1.0, 0.6)
    md.note(d2, 2, 50, 114, 1.6, 1.5)

    with tempfile.TemporaryDirectory() as td:
        for name, mb, dur in [("victory_fanfare", mv, 2.8), ("defeat_sting", md, 2.5)]:
            mid = os.path.join(td, f"{name}.mid")
            wav = os.path.join(td, f"{name}.wav")
            mb.write(mid)
            render_midi_to_wav(mid, wav, gain=0.82)
            out = os.path.join(AUDIO_DIR, f"{name}.ogg")
            encode_oneshot_ogg(wav, out, max_sec=dur, af_chain="aecho=0.8:0.85:38:0.20")
            print(f"Built {out}")


# ==============================================================================
# 4. AMBIENT DESERT WIND & BLOWING SAND (26s Seamless Stereo OGG Loop)
# ==============================================================================
def _biquad_bandpass(x: np.ndarray, sr: int, f0: float, q: float) -> np.ndarray:
    """Fast pure-numpy FFT bandpass filter."""
    n = len(x)
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    bw = f0 / max(q, 0.1)
    resp = 1.0 / np.sqrt(1.0 + ((freqs - f0) / (bw * 0.5 + 1e-6)) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * resp, n=n).astype(np.float32)


def build_desert_wind_ambient():
    rng = np.random.default_rng(20261225)
    dur = 26.0
    sr = SR_MUS
    n = int(dur * sr)
    t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)

    # Periodic LFOs (exact integer cycles over 26s for 100% seamless loop!)
    w1 = 2.0 * np.pi / dur
    gust_l = 0.55 + 0.30 * np.sin(2 * w1 * t + 0.4) + 0.18 * np.sin(5 * w1 * t + 1.7) + 0.10 * np.sin(9 * w1 * t)
    gust_r = 0.55 + 0.30 * np.sin(2 * w1 * t + 1.2) + 0.18 * np.sin(5 * w1 * t + 2.9) + 0.10 * np.sin(9 * w1 * t + 0.9)
    gust_l = np.clip(gust_l, 0.18, 1.15)
    gust_r = np.clip(gust_r, 0.18, 1.15)

    # Sand/dust bursts peak slightly after wind gusts
    sand_l = np.clip(0.25 + 0.55 * (np.sin(3 * w1 * t + 0.9) * 0.5 + 0.5) ** 2.2 + 0.25 * (np.sin(7 * w1 * t + 0.2) * 0.5 + 0.5) ** 2.5, 0.12, 1.0)
    sand_r = np.clip(0.25 + 0.55 * (np.sin(3 * w1 * t + 1.6) * 0.5 + 0.5) ** 2.2 + 0.25 * (np.sin(7 * w1 * t + 1.4) * 0.5 + 0.5) ** 2.5, 0.12, 1.0)

    def make_channel(gust, sand):
        wn = rng.standard_normal(n).astype(np.float32)
        wn2 = rng.standard_normal(n).astype(np.float32)
        # Warm low desert air bed (90-180 Hz)
        air_bed = _biquad_bandpass(wn, sr, 130.0, 1.1) * 0.42
        # Main desert wind body (220-480 Hz)
        wind_lo = _biquad_bandpass(wn, sr, 260.0, 1.6) * gust * 0.50
        wind_mid = _biquad_bandpass(wn2, sr, 460.0, 2.2) * (gust ** 1.3) * 0.28
        # Gentle canyon whistle undertone (subtle, airy, never spooky)
        whistle = _biquad_bandpass(wn, sr, 720.0, 4.5) * (gust ** 2.0) * 0.08
        # Fine blowing sand / dust hiss (2600-5600 Hz)
        sand_hi = _biquad_bandpass(wn2, sr, 3600.0, 1.1) * sand * 0.16
        sand_sparkle = _biquad_bandpass(wn, sr, 5400.0, 1.6) * (sand ** 1.4) * 0.08
        ch = air_bed + wind_lo + wind_mid + whistle + sand_hi + sand_sparkle
        return ch

    left = make_channel(gust_l, sand_l)
    right = make_channel(gust_r, sand_r)
    stereo = np.stack([left, right], axis=1)

    # Normalize gently so ambient sits comfortably underneath music & SFX
    peak = float(np.max(np.abs(stereo))) + 1e-9
    stereo = stereo * (0.48 / peak)

    with tempfile.TemporaryDirectory() as td:
        wav_path = os.path.join(td, "wind.wav")
        pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(2)
            wf.setsampwidth(2)
            wf.setframerate(sr)
            wf.writeframes(pcm.tobytes())
        out_ogg = os.path.join(AUDIO_DIR, "ambient_desert_wind.ogg")
        subprocess.run(
            ["ffmpeg", "-y", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "5", out_ogg],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        print(f"Built {out_ogg} ({dur:.1f}s seamless stereo wind + sand)")


# ==============================================================================
# 5. MULTI-VARIANT GROUNDED ARCADE SFX POOLS (Zero Ghost Sound!)
# ==============================================================================
def _save_wav(name: str, samples: np.ndarray, sr: int = SR_SFX, peak_target: float = 0.88):
    samples = np.nan_to_num(samples.astype(np.float32))
    # Tiny 3ms fade in/out to prevent clicks
    fade = min(int(sr * 0.003), len(samples) // 8)
    if fade > 1:
        samples[:fade] *= np.linspace(0.0, 1.0, fade, dtype=np.float32)
        samples[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)
    pk = float(np.max(np.abs(samples))) + 1e-9
    samples = np.tanh(samples * (peak_target / pk) * 1.1) / np.tanh(1.1) * peak_target
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
    out = os.path.join(AUDIO_DIR, f"{name}.wav")
    with wave.open(out, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def _lp(x: np.ndarray, sr: int, cutoff: float) -> np.ndarray:
    n = len(x)
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    resp = 1.0 / np.sqrt(1.0 + (freqs / max(cutoff, 20.0)) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * resp, n=n).astype(np.float32)


def _hp(x: np.ndarray, sr: int, cutoff: float) -> np.ndarray:
    n = len(x)
    freqs = np.fft.rfftfreq(n, d=1.0 / sr)
    resp = 1.0 / np.sqrt(1.0 + (max(cutoff, 20.0) / (freqs + 1e-5)) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * resp, n=n).astype(np.float32)


def _bp(x: np.ndarray, sr: int, f0: float, q: float = 1.5) -> np.ndarray:
    return _biquad_bandpass(x, sr, f0, q)


def build_all_sfx():
    sr = SR_SFX
    rng = np.random.default_rng(77123)

    # 1. cannon_fire_1..4: punchy breech snap + sub boom + propellant roar
    for v in range(1, 5):
        dur = 0.68 + 0.04 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        f_start = 155.0 + v * 12.0
        f_end = 34.0 + v * 2.5
        phase = 2.0 * np.pi * np.cumsum(f_end + (f_start - f_end) * np.exp(-t * 16.0)) / sr
        sub = np.sin(phase) * np.exp(-t * 5.8) * 1.15
        # Crisp metallic breech transient
        snap = _bp(rng.standard_normal(n), sr, 1800.0 + v * 220.0, 1.4) * np.exp(-t * 48.0) * 0.9
        # Propellant blast roar
        roar = _lp(rng.standard_normal(n), sr, 650.0 + v * 80.0) * np.exp(-t * 5.2) * (1.0 - np.exp(-t * 90.0)) * 0.85
        tail = _bp(rng.standard_normal(n), sr, 240.0 + v * 25.0, 1.1) * np.exp(-t * 3.4) * 0.35
        _save_wav(f"cannon_fire_{v}", sub + snap + roar + tail, sr, 0.92)

    # 2. shell_whistle_1..3: realistic descending aerodynamic whistle + air rush
    for v in range(1, 4):
        dur = 0.72 + 0.06 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        f0 = 1150.0 + v * 90.0
        f1 = 520.0 + v * 40.0
        freq = f0 * ((f1 / f0) ** (t / dur))
        env = np.sin(np.pi * (t / dur)) ** 0.75 * np.exp(-t * 1.1)
        tone = (np.sin(2.0 * np.pi * np.cumsum(freq) / sr) * 0.22 +
                np.sin(2.0 * np.pi * np.cumsum(freq * 1.5) / sr) * 0.06) * env
        air = _bp(rng.standard_normal(n), sr, 900.0 + v * 120.0, 1.8) * env * 0.45
        _save_wav(f"shell_whistle_{v}", tone + air, sr, 0.72)

    # 3. explosion_heavy_1..4: huge shockwave + fire crackle + masonry debris
    for v in range(1, 5):
        dur = 1.25 + 0.08 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        f_sub = 95.0 + v * 7.0
        sub = np.sin(2.0 * np.pi * np.cumsum(28.0 + f_sub * np.exp(-t * 9.5)) / sr) * np.exp(-t * 3.1) * 1.25
        blast = _lp(rng.standard_normal(n), sr, 900.0 + v * 110.0) * np.exp(-t * 3.8) * 1.0
        crackle_env = np.exp(-t * 4.5) * (0.5 + 0.5 * np.abs(_lp(rng.standard_normal(n), sr, 24.0)))
        crackle = _bp(rng.standard_normal(n), sr, 2600.0 + v * 280.0, 1.2) * crackle_env * 0.65
        # Delayed stone clatter pops
        debris = np.zeros(n, dtype=np.float32)
        for _ in range(7):
            off = int(rng.uniform(0.18, 0.75) * sr)
            plen = min(int(0.06 * sr), n - off)
            if plen > 20:
                pt = np.linspace(0, plen / sr, plen, dtype=np.float32)
                pop = _bp(rng.standard_normal(plen), sr, rng.uniform(700, 1900), 2.5) * np.exp(-pt * 55.0)
                debris[off:off+plen] += pop * rng.uniform(0.15, 0.35)
        _save_wav(f"explosion_heavy_{v}", sub + blast + crackle + debris, sr, 0.94)

    # 4. explosion_small_1..4: tight mortar/barrel pop + punchy crack
    for v in range(1, 5):
        dur = 0.62 + 0.04 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        sub = np.sin(2.0 * np.pi * np.cumsum(42.0 + (120.0 + v * 10) * np.exp(-t * 16.0)) / sr) * np.exp(-t * 6.5) * 1.05
        crack = _bp(rng.standard_normal(n), sr, 1400.0 + v * 200.0, 1.1) * np.exp(-t * 18.0) * 0.85
        puff = _lp(rng.standard_normal(n), sr, 750.0 + v * 90.0) * np.exp(-t * 6.0) * 0.7
        _save_wav(f"explosion_small_{v}", sub + crack + puff, sr, 0.90)

    # 5. impact_stone_1..4: dry mudbrick/sandstone crunch + resonant crack + pebbles
    for v in range(1, 5):
        dur = 0.34 + 0.03 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        thud = np.sin(2.0 * np.pi * (110.0 + v * 14.0) * t * np.exp(-t * 8.0)) * np.exp(-t * 22.0) * 0.75
        crunch = _bp(rng.standard_normal(n), sr, 1100.0 + v * 210.0, 1.3) * np.exp(-t * 24.0) * 0.95
        grit = _hp(rng.standard_normal(n), sr, 2400.0) * np.exp(-t * 16.0) * 0.45
        _save_wav(f"impact_stone_{v}", thud + crunch + grit, sr, 0.86)

    # 6. impact_wood_1..4: hollow timber thump + dry wooden crack/splinter
    for v in range(1, 5):
        dur = 0.32 + 0.025 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        f_body = 190.0 + v * 22.0
        hollow = (np.sin(2.0 * np.pi * f_body * t) * 0.65 + np.sin(2.0 * np.pi * f_body * 2.15 * t) * 0.30) * np.exp(-t * 24.0)
        splinter = _bp(rng.standard_normal(n), sr, 2100.0 + v * 260.0, 1.8) * np.exp(-t * 34.0) * 0.85
        # Secondary mini-snap
        snap2 = np.zeros(n, dtype=np.float32)
        off = int(sr * (0.035 + 0.008 * v))
        plen = min(int(sr * 0.05), n - off)
        pt = np.linspace(0, plen / sr, plen, dtype=np.float32)
        snap2[off:off+plen] = _bp(rng.standard_normal(plen), sr, 2600.0, 2.0) * np.exp(-pt * 65.0) * 0.55
        _save_wav(f"impact_wood_{v}", hollow + splinter + snap2, sr, 0.86)

    # 7. collapse_rumble_1..4: tumbling masonry cascade + dust avalanche
    for v in range(1, 5):
        dur = 1.05 + 0.08 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        env = (1.0 - np.exp(-t * 14.0)) * np.exp(-t * 2.3)
        rumble = _lp(rng.standard_normal(n), sr, 260.0 + v * 30.0) * env * 1.1
        rattle = np.zeros(n, dtype=np.float32)
        for _ in range(11):
            off = int(rng.uniform(0.02, dur - 0.12) * sr)
            plen = min(int(0.07 * sr), n - off)
            pt = np.linspace(0, plen / sr, plen, dtype=np.float32)
            brick = _bp(rng.standard_normal(plen), sr, rng.uniform(550, 1750), 1.8) * np.exp(-pt * 38.0)
            rattle[off:off+plen] += brick * rng.uniform(0.20, 0.45)
        _save_wav(f"collapse_rumble_{v}", rumble + rattle, sr, 0.88)

    # 8. fighter_defeat_1..4 (REPLACES cheesy ghost_rise!):
    # Crisp, grounded arcade defeat cue: solid knockback thud + dry dust puff + short decisive low-mid grunt/drop
    for v in range(1, 5):
        dur = 0.38 + 0.03 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        # Solid grounded knockback thud
        f_thud = 140.0 + v * 10.0
        thud = np.sin(2.0 * np.pi * np.cumsum(48.0 + f_thud * np.exp(-t * 22.0)) / sr) * np.exp(-t * 16.0) * 0.95
        # Short dry sand/cloth hit puff
        puff = _bp(rng.standard_normal(n), sr, 1300.0 + v * 180.0, 1.3) * np.exp(-t * 26.0) * 0.65
        # Subtle low decisive arcade "ko" drop (very short, grounded, non-spooky)
        f_drop = 220.0 + v * 16.0
        drop = np.sin(2.0 * np.pi * np.cumsum(f_drop * np.exp(-t * 5.5)) / sr) * np.exp(-t * 14.0) * 0.30
        # Secondary gear/weapon clatter onto stone
        clatter = np.zeros(n, dtype=np.float32)
        off = int(sr * (0.09 + 0.015 * v))
        plen = min(int(sr * 0.08), n - off)
        pt = np.linspace(0, plen / sr, plen, dtype=np.float32)
        clatter[off:off+plen] = _bp(rng.standard_normal(plen), sr, 2200.0 + v * 150.0, 2.4) * np.exp(-pt * 45.0) * 0.38
        _save_wav(f"fighter_defeat_{v}", thud + puff + drop + clatter, sr, 0.84)

    # 9. fighter_fall_1..4: body hit/tumble thud + dusty cloth rustle
    for v in range(1, 5):
        dur = 0.28 + 0.02 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        thud = np.sin(2.0 * np.pi * np.cumsum(55.0 + (110.0 + v * 12.0) * np.exp(-t * 26.0)) / sr) * np.exp(-t * 19.0) * 0.90
        rustle = _bp(rng.standard_normal(n), sr, 950.0 + v * 140.0, 1.4) * np.exp(-t * 20.0) * 0.55
        _save_wav(f"fighter_fall_{v}", thud + rustle, sr, 0.80)

    # 10. fighter_taunt_1..3: subtle crisp rifle-bolt rack / alert bark (grounded, not annoying)
    for v in range(1, 4):
        dur = 0.26 + 0.02 * v
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        # Metallic bolt clack-clack
        c1 = _bp(rng.standard_normal(n), sr, 2800.0 + v * 250.0, 3.0) * np.exp(-t * 55.0) * 0.70
        off = int(sr * 0.085)
        c2 = np.zeros(n, dtype=np.float32)
        plen = n - off
        pt = np.linspace(0, plen / sr, plen, dtype=np.float32)
        c2[off:] = _bp(rng.standard_normal(plen), sr, 3400.0 + v * 220.0, 3.2) * np.exp(-pt * 62.0) * 0.65
        body = _bp(rng.standard_normal(n), sr, 600.0 + v * 60.0, 2.0) * np.exp(-t * 28.0) * 0.35
        _save_wav(f"fighter_taunt_{v}", c1 + c2 + body, sr, 0.72)

    # 11. ui_click_1..3: crisp warm tactile stone/wood tap
    for v in range(1, 4):
        dur = 0.075
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        f = 780.0 + v * 75.0
        tap = np.sin(2.0 * np.pi * f * t * np.exp(-t * 14.0)) * np.exp(-t * 68.0) * 0.75
        tick = _bp(rng.standard_normal(n), sr, 2600.0 + v * 200.0, 2.2) * np.exp(-t * 95.0) * 0.45
        _save_wav(f"ui_click_{v}", tap + tick, sr, 0.70)

    # 12. coin_pickup_1..3: bright metallic gold dinar clink
    for v in range(1, 4):
        dur = 0.32
        n = int(sr * dur)
        t = np.linspace(0.0, dur, n, endpoint=False, dtype=np.float32)
        base = 1760.0 + v * 110.0
        clink = (np.sin(2.0 * np.pi * base * t) * 0.55 +
                 np.sin(2.0 * np.pi * base * 1.498 * t) * 0.35 +
                 np.sin(2.0 * np.pi * base * 2.24 * t) * 0.18) * np.exp(-t * 13.0)
        # Second shimmer harmonic slightly delayed
        off = int(sr * 0.055)
        clink2 = np.zeros(n, dtype=np.float32)
        plen = n - off
        pt = np.linspace(0, plen / sr, plen, dtype=np.float32)
        clink2[off:] = (np.sin(2.0 * np.pi * (base * 1.25) * pt) * 0.45 +
                        np.sin(2.0 * np.pi * (base * 1.87) * pt) * 0.25) * np.exp(-pt * 14.0)
        _save_wav(f"coin_pickup_{v}", clink + clink2, sr, 0.78)

    print("Built all 43 multi-variant SFX .wav files!")


def cleanup_old_single_audio():
    # Remove old single-sample wavs & cheesy ghost_rise.wav and their .import files
    old_names = [
        "ghost_rise.wav", "ambient_desert_wind.wav", "cannon_fire.wav",
        "shell_whistle.wav", "explosion_small.wav", "explosion_heavy.wav",
        "impact_wood.wav", "impact_stone.wav", "collapse_rumble.wav",
        "fighter_taunt.wav", "fighter_fall.wav", "ui_click.wav",
        "victory_fanfare.wav", "defeat_sting.wav",
    ]
    removed = 0
    for fn in old_names:
        for p in (os.path.join(AUDIO_DIR, fn), os.path.join(AUDIO_DIR, fn + ".import")):
            if os.path.exists(p):
                os.remove(p)
                removed += 1
    print(f"Cleaned up {removed} legacy audio/import files (including ghost_rise.wav)")


if __name__ == "__main__":
    cleanup_old_single_audio()
    build_home_music()
    build_battle_music()
    build_stingers()
    build_desert_wind_ambient()
    build_all_sfx()
    print("ALL AUDIO OVERHAUL ASSETS COMPLETE!")
