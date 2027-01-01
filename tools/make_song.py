#!/usr/bin/env python3
"""Makes three Surfside sounds: ukulele_loop.wav, surf_slide_loop.wav and splash.wav.

Usage: python3 make_song.py /path/to/GeneralUser-GS.sf2 OUT_DIR [--stems DIR] [--only song|slide|splash]

Needs: fluidsynth on the PATH, and the Python packages numpy, scipy and mido.
Instruments: GeneralUser GS 2.0.3 by S. Christian Collins
(https://www.schristiancollins.com/generaluser), whose licence allows free use in any music.
The song is an original composition written for Surfside.
"""
import argparse, os, subprocess, tempfile
import mido
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, resample_poly, sosfilt, sosfiltfilt

SR = 32000
BEAT_N = 17143                     # samples in a beat: 111.999 bpm, and a whole number of samples
BEAT = BEAT_N / SR
SWING = 0.58
BARS = 40
LOOP_N = BARS * 4 * BEAT_N         # 85.7 s
LEAD, TAIL = 0.5, 4.0              # extra time rendered around the loop, folded back in afterwards
db = lambda x: 10 ** (x / 20)

# ---------------------------------------------------------------- fluidsynth
class Stem:
    """Collects timed MIDI events (seconds) and renders them dry through the SoundFont."""
    def __init__(self, bank, prog, chans=(0,), bend=0):
        self.ev, self.chans, self.k = [], list(chans), 0
        for c in self.chans:
            self.cc(-LEAD, c, 0, bank)             # GS mode: CC0 is the bank number
            self.ev.append((-LEAD, 1, mido.Message('program_change', channel=c, program=prog)))
            self.cc(-LEAD, c, 7, 110)
            if bend:                                # pitch bend range in semitones
                for n, v in ((101, 0), (100, 0), (6, bend), (38, 0)):
                    self.cc(-LEAD + .01, c, n, v)
        self.range = bend
    def cc(self, t, c, n, v):
        self.ev.append((t, 0, mido.Message('control_change', channel=c, control=n, value=v)))
    def note(self, t, dur, pitch, vel, ch=0):
        v = int(np.clip(round(vel), 1, 127))
        self.ev.append((t, 4, mido.Message('note_on', channel=ch, note=pitch, velocity=v)))
        self.ev.append((t + dur, 2, mido.Message('note_off', channel=ch, note=pitch)))
    def pitch(self, t, semis, ch):
        v = int(np.clip(round(semis / self.range * 8192), -8192, 8191))
        self.ev.append((t, 3, mido.Message('pitchwheel', channel=ch, pitch=v)))
    def render(self, sf, fold=True):
        mid = mido.MidiFile(ticks_per_beat=5000)   # 0.1 ms ticks at 120 bpm
        tr = mido.MidiTrack(); mid.tracks.append(tr); last = 0
        for t, _, m in sorted(self.ev, key=lambda e: (round(e[0] * 1e4), e[1])):
            tick = max(0, int(round((t + LEAD) * 1e4)))
            tr.append(m.copy(time=tick - last)); last = tick
        end = int((LEAD + LOOP_N / SR + TAIL) * 1e4)
        tr.append(mido.Message('control_change', control=3, value=0, time=max(0, end - last)))
        with tempfile.TemporaryDirectory() as d:
            mid.save(d + '/a.mid')
            # Rendered at 64 kHz because fluidsynth places events on 64-sample steps (1 ms here).
            subprocess.run(['fluidsynth', '-ni', '-q', '-R', '0', '-C', '0', '-r', '64000', '-g', '0.7',
                            '-o', 'synth.midi-bank-select=gs', '-o', 'synth.polyphony=256',
                            '-F', d + '/a.wav', sf, d + '/a.mid'], check=True, stdout=subprocess.DEVNULL)
            x = wavfile.read(d + '/a.wav')[1].astype(np.float64) / 32768
        x = resample_poly(x, 1, 2, axis=0)
        return fold_loop(x) if fold else x

def fold_loop(x):
    """Wrap everything before the start and past the end back into the loop."""
    lead, out = int(LEAD * SR), np.zeros((LOOP_N, 2))
    idx = (np.arange(len(x)) - lead) % LOOP_N
    for c in (0, 1):
        out[:, c] = np.bincount(idx, x[:, c], LOOP_N)
    return out

# ---------------------------------------------------------------- the song
CH = {'C': (67, 60, 64, 72), 'A7': (67, 61, 64, 69), 'D7': (69, 62, 66, 69), 'G7': (67, 62, 65, 71),
      'F': (69, 60, 65, 69), 'Fm': (68, 60, 65, 72), 'Am': (69, 60, 64, 69)}     # strings g C E A
VAMP = 'D7 G7 C C'.split()
A = 'C C A7 A7 D7 G7 C G7'.split()
B = 'F Fm C A7 D7 D7 G7 G7'.split()
FORM = VAMP + A + A + B + A + VAMP
BASS = {'C': (36, 43), 'A7': (45, 40), 'D7': (38, 45), 'G7': (43, 38), 'F': (41, 36), 'Fm': (41, 36), 'Am': (45, 40)}
I, A1, A2, BB, A3, V = 0, 4, 12, 20, 28, 36

def at(bar, beat):
    """Seconds for a written position; off-beat eighths are swung."""
    whole = np.floor(beat + 1e-6); f = beat - whole
    f = f * SWING / .5 if f <= .5 else SWING + (f - .5) * (1 - SWING) / .5
    return (bar * 4 + whole + f) * BEAT

# (beat, length, pitch or (low, high), slide)   slide: s = long slide up, g = small grace slide, '' = none
TUNE_A = [
  [(1, .5, 67, ''), (1.5, .5, 72, ''), (2, 1.9, 76, 's')],
  [(0, .5, 74, ''), (.5, .5, 72, ''), (1, 1.4, 69, 'g'), (3, .5, 67, ''), (3.5, .5, 69, '')],
  [(0, 1.4, 73, 'g'), (1.5, .5, 76, ''), (2, 1.4, 79, 's'), (3.5, .5, 76, '')],
  [(0, 2.2, 76, 'g')],
  [(1, .5, 69, ''), (1.5, .5, 74, ''), (2, 1.4, 78, 's'), (3.5, .5, 76, '')],
  [(0, 1.4, 74, 'g'), (1.5, .5, 71, ''), (2, .9, 77, 'g'), (3, .9, 74, '')],
  [(0, 3.0, (67, 76), 's')],
  []]
TUNE_A2 = [
  [(1, .5, 67, ''), (1.5, .5, 72, ''), (2, .9, 76, 'g'), (3, .9, 79, '')],
  [(0, 1.0, 81, 's'), (1, .5, 79, ''), (1.5, 1.5, 76, 'g')],
  [(0, .5, 79, ''), (.5, .5, 76, ''), (1, 2.3, 73, 's')],
  [(1, .5, 69, ''), (1.5, .5, 73, ''), (2, 1.9, 76, 's')],
  [(0, 1.4, 78, 's'), (1.5, .5, 81, ''), (2, .9, 78, ''), (3, .9, 74, '')],
  [(0, 1.4, 77, 'g'), (1.5, .5, 74, ''), (2, 1.4, 71, 'g')],
  [(0, 3.0, (64, 72), 's')],
  []]
TUNE_A3 = [
  [(1, .5, 67, ''), (1.5, .5, 72, ''), (2, 1.9, (67, 76), 's')],
  [(0, .5, 74, ''), (.5, .5, 72, ''), (1, 1.4, 69, 'g'), (3, .5, 67, ''), (3.5, .5, 69, '')],
  [(0, 1.4, 73, 'g'), (1.5, .5, 76, ''), (2, 1.9, (69, 79), 's')],
  [(0, 2.2, 76, 'g')],
  TUNE_A2[4], TUNE_A2[5],
  [(0, 3.2, (64, 72), 's')],
  [(2, .5, 71, ''), (2.5, .5, 74, ''), (3, .9, 76, 'g')]]
WHISTLE_B = [
  [(0, 1.5, 81), (1.5, .5, 79), (2, 1.8, 77)], [(0, 1.5, 80), (1.5, .5, 77), (2, 1.8, 72)],
  [(1, .5, 72), (1.5, .5, 76), (2, 1.8, 79)], [(0, 1.5, 76), (1.5, .5, 79), (2, .95, 76), (3, .9, 73)],
  [(0, .5, 74), (.5, .5, 78), (1, 1.9, 81), (3, .9, 78)], [(0, 1, 76), (1, 1.9, 74)],
  [(1, .5, 74), (1.5, .5, 77), (2, 1.5, 83), (3.5, .5, 81)], [(0, 2.3, 79)]]
STEEL_B = [[(0, 3, (69, 77), 's')], [(0, 3, (68, 77), 'g')], [(0, 2.8, (67, 76), 's')], [(2, 1.8, (67, 76), 'g')],
           [(0, 2.8, (69, 78), 's')], [(2, .5, 74, ''), (2.5, .5, 76, ''), (3, .9, 78, 'g')],
           [(0, 2.8, (65, 74), 's')], [(1, .5, 71, ''), (1.5, .5, 74, ''), (2, 1.6, 77, 's')]]
STEEL_V = [[(0, 1.8, (69, 78), 's'), (2, 1.6, 76, 'g')], [(0, 1.8, (65, 74), 'g'), (2, 1.6, 71, 'g')],
           [(0, 1.8, (67, 76), 's'), (2, 2.8, (76, 84), 's')], []]
# Second ukulele, plucked: (bar, beat, pitch)
PLUCK = [(0, 0, 78), (0, .5, 74), (0, 1, 81), (0, 2, 78), (0, 2.5, 76), (0, 3, 74), (1, 0, 77), (1, .5, 74), (1, 1, 79),
  (1, 2, 77), (1, 2.5, 74), (1, 3, 71), (2, 0, 72), (2, 1, 76), (2, 1.5, 79), (2, 2, 84), (3, 1, 79), (3, 1.5, 76), (3, 2, 72),
  (A1+3, 2.5, 73), (A1+3, 3, 76), (A1+3, 3.5, 79), (A1+6, 3, 79), (A1+6, 3.5, 76), (A1+7, 0, 74), (A1+7, 1, 77), (A1+7, 1.5, 79),
  (A1+7, 2, 83), (A1+7, 3, 79),
  (A2, 0, 84), (A2, .5, 79), (A2+1, 3, 79), (A2+1, 3.5, 84), (A2+2, 3, 76), (A2+2, 3.5, 79), (A2+3, 0, 81), (A2+3, .5, 76),
  (A2+5, 3.5, 79), (A2+6, 2, 76), (A2+6, 2.5, 79), (A2+6, 3, 84), (A2+7, 0, 83), (A2+7, .5, 79), (A2+7, 1, 77), (A2+7, 2, 74),
  (A2+7, 2.5, 77), (A2+7, 3, 79),
  (BB+2, 0, 84), (BB+2, .5, 79), (BB+5, 3, 81), (BB+5, 3.5, 78), (BB+7, 3, 83), (BB+7, 3.5, 79),
  (A3+3, 2.5, 73), (A3+3, 3, 76), (A3+3, 3.5, 79), (A3+6, 3, 76), (A3+6, 3.5, 79), (A3+7, 0, 83), (A3+7, 1, 79),
  (V+3, 1, 84), (V+3, 1.5, 79), (V+3, 2, 76), (V+3, 3, 72), (V+3, 3.5, 76)]

# One bar of strumming: eighth slot -> (stroke, velocity). X is a muted chuck.
ISLAND = {0: ('D', 90), 2: ('D', 103), 3: ('U', 70), 5: ('U', 76), 6: ('D', 98), 7: ('U', 68)}
CHUCK = {0: ('D', 93), 2: ('X', 96), 3: ('U', 74), 5: ('U', 78), 6: ('X', 96), 7: ('U', 70)}
HALF = {0: ('D', 92), 2: ('D', 98), 3: ('U', 72), 5: ('U', 76), 6: ('X', 94), 7: ('U', 70)}
LAST = {0: ('D', 96), 2: ('D', 90), 3: ('U', 70), 4: ('D', 84), 5: ('U', 76), 6: ('D', 98), 7: ('U', 74)}

def strum_plan(bar):
    if bar in (A1 + 7, A2 + 7, BB + 7, V + 3): return LAST
    if BB <= bar < A3: return CHUCK if bar % 2 else HALF
    if A2 <= bar < BB: return HALF if bar % 2 else ISLAND
    return HALF if bar % 4 == 3 else ISLAND

def make_song(sf, stems_dir=None):
    rng = np.random.default_rng(808)
    jit = lambda ms: float(np.clip(rng.normal(0, ms), -2.2 * ms, 2.2 * ms)) / 1000

    # strummed ukulele: one channel per string, so a new stroke stops the old note on that string
    strokes = []
    for bar, name in enumerate(FORM):
        for slot, (kind, vel) in sorted(strum_plan(bar).items()):
            strokes.append((at(bar, slot / 2) + jit(4), kind, vel * (1 + rng.normal(0, .035)), CH[name]))
    uke, chuck, chuck_t = Stem(8, 24, range(4)), Stem(8, 24, range(4)), []
    for i, (t, kind, vel, notes) in enumerate(strokes):
        t_next = strokes[i + 1][0] if i + 1 < len(strokes) else LOOP_N / SR + strokes[0][0]
        order = [3, 2, 1, 0] if kind == 'U' else [0, 1, 2, 3]
        gap = rng.uniform(.008, .010) if kind == 'U' else rng.uniform(.009, .0135)
        if kind == 'X': gap = .005; chuck_t.append(t)
        for k, s in enumerate(order):
            if kind == 'U' and k == 3 and rng.random() < .6: continue      # up strokes often miss the last string
            v = vel * (1 + rng.normal(0, .03)) * (1 - .05 * k if kind == 'U' else .93 + .025 * k)
            on = t + k * gap + jit(.6)
            (chuck if kind == 'X' else uke).note(on, .2 if kind == 'X' else max(.05, t_next + k * .009 - .004 - on),
                                                 notes[s], v, s)
    pick = Stem(8, 24, range(4))
    for i, (bar, beat, p) in enumerate(PLUCK):
        pick.note(at(bar, beat) + jit(5), .62, p, 88 + rng.normal(0, 5) + (5 if beat % 1 == 0 else -4), i % 4)

    # lap steel: a channel per note in turn, each with its own slide and vibrato
    steel = Stem(8, 26, range(8), bend=3)
    tune = [(A1, TUNE_A), (A2, TUNE_A2), (BB, STEEL_B), (A3, TUNE_A3), (V, STEEL_V)]
    k = 0
    for start, bars in tune:
        for b, notes in enumerate(bars):
            for beat, length, p, slide in notes:
                ch = k % 8; k += 1
                t = at(start + b, beat) + .006 + jit(6)
                dur = length * BEAT * .97
                two = isinstance(p, tuple)
                vel = (82 if start != BB else 74) + (5 if slide == 's' else 0) + rng.normal(0, 3)
                depth, st = {'s': (2.0, .105), 'g': (.9, .055), '': (0, 0)}[slide]
                if slide == 's': t -= .025                    # lean into a slide so it lands near the beat
                for j, q in enumerate(p if two else (p,)):
                    steel.note(t, dur, q, vel - (9 if two and j == 0 else 0), ch)
                end = t + dur + .25
                for u in np.arange(0, end - t, .008):
                    x = np.clip(u / st, 0, 1) if st else 1
                    bend = -depth * (1 - x * x * (3 - 2 * x))
                    amp = .17 * np.clip((u - .34) / .4, 0, 1) if length >= 1.4 else 0
                    steel.pitch(t + u - .001, bend + amp * np.sin(2 * np.pi * 5.1 * (u - .34)), ch)

    # whistle: an octave above the written tune, where people really whistle
    whis = Stem(0, 78, range(4), bend=2)
    wl = [(BB + b, *n) for b, bar in enumerate(WHISTLE_B) for n in bar]
    wl += [(A3 + 4 + b, *n[:2], n[2] if not isinstance(n[2], tuple) else n[2][1]) for b, bar in enumerate(TUNE_A3[4:7]) for n in bar]
    for i, (bar, beat, length, p) in enumerate(wl):
        t, dur, ch = at(bar, beat) + .008 + jit(7), length * BEAT * .93, i % 4
        whis.note(t, dur, p + 12, (88 if bar < A3 else 74) + rng.normal(0, 3), ch)
        for u in np.arange(0, dur + .15, .008):
            amp = .16 * np.clip((u - .3) / .35, 0, 1)
            whis.pitch(t + u - .001, -.5 * max(0, 1 - u / .05) + amp * np.sin(2 * np.pi * 5.4 * u), ch)

    bass = Stem(0, 32, range(2))
    for bar, name in enumerate(FORM):
        r, f = BASS[name]
        nxt = BASS[FORM[(bar + 1) % BARS]][0]
        bass.note(at(bar, 0) + jit(4), 1.75 * BEAT, r, 96 + rng.normal(0, 3), 0)
        if bar % 4 == 3 and name != 'Fm':                     # a walking step into the next chord
            bass.note(at(bar, 2) + jit(4), .95 * BEAT, f, 88, 1)
            step = {36: 38, 38: 40, 41: 40}.get(nxt, nxt - 2)
            bass.note(at(bar, 3) + jit(4), .9 * BEAT, step, 80, 0)
        else:
            bass.note(at(bar, 2) + jit(4), 1.7 * BEAT, f, 88 + rng.normal(0, 3), 1)

    shak = Stem(120, 0)
    for bar in range(BARS):
        for s in range(8):
            v = (74 if s % 4 == 2 else 58) if s % 2 == 0 else 46
            shak.note(at(bar, s / 2) + jit(5), .1, 82, v + rng.normal(0, 5))
    bong = Stem(120, 0)
    for bar in range(4, BARS):
        hits = [(1.5, 60, 60), (3, 61, 66), (3.5, 60, 56)] if bar % 2 else [(2.5, 61, 58)]
        if bar % 8 == 3: hits = [(2, 60, 62), (2.5, 60, 54), (3, 61, 70), (3.5, 61, 58)]
        for beat, n, v in hits:
            bong.note(at(bar, beat) + jit(6), .2, n, v + rng.normal(0, 4))

    s = {n: st.render(sf) for n, st in dict(uke=uke, pick=pick, steel=steel, whistle=whis, bass=bass, shaker=shak, bongo=bong).items()}
    # chucks: real strings damped by the palm, so cut the sampled ring to a few hundredths of a second
    c = chuck.render(sf, fold=False); env = np.zeros(len(c))
    for t in chuck_t:
        a = int((t + LEAD - .004) * SR); m = int(.16 * SR); u = np.arange(m) / SR
        env[a:a + m] = np.maximum(env[a:a + m], np.where(u < .022, 1, np.exp(-(u - .022) / .016)))
    s['chuck'] = fold_loop(c * env[:, None])

    # tone, level (dB RMS while playing) and position for each stem
    eq = dict(uke=(150, None), pick=(220, None), chuck=(300, None), steel=(170, 5200), whistle=(500, 6500),
              bass=(35, 2600), shaker=(2500, 11000), bongo=(130, 7000))
    lvl = dict(uke=-18.5, pick=-25.5, chuck=-25, steel=-22.2, whistle=-28.5, bass=-22.3, shaker=-34, bongo=-30.5)
    pan = dict(uke=-.12, pick=.42, chuck=-.12, steel=.16, whistle=-.28, bass=0, shaker=.5, bongo=-.45)
    send = dict(uke=.16, pick=.22, chuck=.14, steel=.30, whistle=.36, bass=.04, shaker=.16, bongo=.24)
    dry, wet = np.zeros((LOOP_N, 2)), np.zeros((LOOP_N, 2))
    report = {}
    for n, x in s.items():
        x = x.mean(1, keepdims=True) * .75 + x * .25           # keep a little of the sample's own width
        x = circ(x, lambda y: band(y, *eq[n]))
        if n == 'uke':                                         # some finger and string definition
            x = x + .35 * circ(x, lambda y: band(y, 2200, 6500))
        x *= db(lvl[n]) / active_rms(x)
        th = (pan[n] + 1) * np.pi / 4
        x = x * np.array([np.cos(th), np.sin(th)]) * np.sqrt(2)
        report[n] = x; dry += x; wet += x * send[n]
    mix = dry + room(wet, rng)
    mix = circ(mix, lambda y: band(y, 32, None))
    mix = limit(mix * db(-16) / loud_rms(mix), db(-1.6))
    if stems_dir:
        os.makedirs(stems_dir, exist_ok=True)
        for n, x in report.items(): save(f'{stems_dir}/{n}.wav', x, SR)
    return mix

# ---------------------------------------------------------------- audio helpers
def band(x, lo=None, hi=None, order=2, sr=SR):
    if lo: x = sosfilt(butter(order, lo, 'high', fs=sr, output='sos'), x, axis=0)
    if hi: x = sosfilt(butter(order, hi, 'low', fs=sr, output='sos'), x, axis=0)
    return x

def circ(x, f, pad=SR):
    """Run a filter over a loop as if it had already been looping."""
    return f(np.concatenate([x[-pad:], x]))[pad:]

def active_rms(x):
    b = np.sqrt((x[:len(x) // 3200 * 3200].reshape(-1, 3200, 2) ** 2).mean((1, 2)))
    return np.sqrt((b[b > b.max() * .1] ** 2).mean())

def loud_rms(x):
    """RMS over the range the ear weighs most; close to a K-weighted level."""
    y = circ(x, lambda z: band(z, 60)); y = y + .5 * circ(x, lambda z: band(z, 2000))
    return np.sqrt((y ** 2).sum(1).mean())

def room(x, rng):
    """Small warm wooden room. Circular convolution puts the tail back at the loop start."""
    m = int(.9 * SR); t = np.arange(m) / SR; ir = np.zeros((m, 2))
    for c in (0, 1):
        n = rng.normal(0, 1, m)
        lo = sosfilt(butter(1, 1400, fs=SR, output='sos'), n) * 10 ** (-3 * t / .62) * 1.6
        hi = sosfilt(butter(1, [1400, 5200], 'band', fs=SR, output='sos'), n) * 10 ** (-3 * t / .38)
        ir[:, c] = (lo + hi) * np.clip((t - .012) / .012, 0, 1)
        ir[:, c] /= np.sqrt((ir[:, c] ** 2).sum())
        for ms in (7.3, 11.9, 17.1, 23.7):                    # early reflections
            ir[int((ms + 1.7 * c) * SR / 1000), c] += .35 * (1 - ms / 40)
    ir = band(ir, 180)
    F = np.fft.rfft(x, axis=0) * np.fft.rfft(ir, LOOP_N, axis=0)
    return np.fft.irfft(F, LOOP_N, axis=0)

def limit(x, ceil):
    """Look-ahead peak limiter, run circularly so the gain matches across the seam."""
    from scipy.ndimage import minimum_filter1d, uniform_filter1d
    need = np.minimum(1, ceil / np.maximum(np.abs(x).max(1), 1e-9))
    g = minimum_filter1d(need, 641, mode='wrap')               # 10 ms each side
    g = uniform_filter1d(uniform_filter1d(g, 321, mode='wrap'), 321, mode='wrap')
    return x * g[:, None]

def save(path, x, sr):
    x = x + np.random.default_rng(1).triangular(-1, 0, 1, x.shape) / 32768
    wavfile.write(path, sr, np.clip(np.round(x * 32767), -32768, 32767).astype(np.int16))

# ---------------------------------------------------------------- board on water
def wrap_noise(rng, n, lo, hi, sr, slope=0.0):
    """Noise that repeats perfectly after n samples. slope is dB per octave; edges are soft."""
    f = np.fft.rfftfreq(n, 1 / sr); f[0] = 1e-3
    mag = (f / max(lo, 1)) ** (slope / 6.02) / np.sqrt((1 + (lo / f) ** 6) * (1 + (f / hi) ** 6))
    x = np.fft.irfft(mag * np.exp(2j * np.pi * rng.random(len(f))), n)
    return x / x.std()

def flutter(rng, n, lo, hi, sr, depth):
    """Irregular level movement with no fixed beat, looping like the noise."""
    x = 1.8 * np.tanh(wrap_noise(rng, n, lo, hi, sr, -3) / 1.8)     # no freak surges that would mark each repeat
    return np.exp(depth * x - depth ** 2 / 2)

def drops(rng, n, sr, count, f_lo, f_hi, t0=None):
    """Small bubbles: short tones that bend upward as the bubble closes."""
    out = np.zeros((n, 2))
    for i in range(count):
        f = np.exp(rng.uniform(np.log(f_lo), np.log(f_hi))); tau = rng.uniform(5, 13) / f
        m = int(min(6 * tau, .12) * sr); t = np.arange(m) / sr
        y = np.sin(2 * np.pi * (f * t + f * rng.uniform(1, 5) * t * t) + rng.uniform(0, 6)) * np.exp(-t / tau) * np.minimum(1, t / .0015)
        y *= rng.lognormal(-1.2, .7); p = rng.uniform(.2, .8)
        a = rng.integers(0, n) if t0 is None else int(t0[i] * sr)
        idx = (a + np.arange(m)) % n
        out[idx, 0] += y * np.sqrt(1 - p); out[idx, 1] += y * np.sqrt(p)
    return out

def font_loop(sf, bank, prog, notes, secs, n):
    """A sampled water preset, cut to n samples with an equal-power crossfade into itself."""
    st = Stem(bank, prog)
    for p, v in notes: st.note(0, secs, p, v)
    x = st.render(sf, fold=False)[int((LEAD + 1.5) * SR):]
    xf = SR; y = x[:n + xf].copy(); u = np.linspace(0, np.pi / 2, xf)[:, None]
    y[:xf] = y[:xf] * np.sin(u) + y[n:n + xf] * np.cos(u)
    y = y[:n]; return y / (np.sqrt((y ** 2).mean()) + 1e-9)

def make_slide(sf):
    rng = np.random.default_rng(77); n = 9 * SR
    out = np.zeros((n, 2))
    #      lo    hi   slope level  flutter band  depth
    bands = [(70, 220, -2, .34, .3, 3, .32), (220, 700, -2, .48, .3, 6, .40), (700, 1800, -2, .50, .4, 9, .44),
             (1800, 4200, -2, .46, .8, 15, .52), (4200, 8500, -2, .34, 2, 24, .66), (8500, 14500, -2, .17, 3, 32, .78)]
    for lo, hi, sl, lev, m0, m1, d in bands:
        both, shared = wrap_noise(rng, n, lo, hi, SR, sl), flutter(rng, n, m0, m1, SR, d * .8)
        for c in (0, 1):
            own = wrap_noise(rng, n, lo, hi, SR, sl); w = .85 if lo < 200 else .45
            out[:, c] += lev * (w * both + np.sqrt(1 - w * w) * own) * shared * flutter(rng, n, m0, m1, SR, d * .6)
    # flecks of spray thrown up by the rail, in uneven clumps
    dens = flutter(rng, n, .3, 4, SR, .8); p = dens / dens.sum()
    hit = np.zeros((n, 2))
    for a in rng.choice(n, 420, p=p):
        m = int(rng.uniform(.006, .045) * SR); e = np.exp(-np.arange(m) / (m / 4.5)) * np.minimum(1, np.arange(m) / 24)
        pos = rng.uniform(.15, .85); g = rng.lognormal(-.9, .6)
        hit[(a + np.arange(m)) % n] += (g * e * rng.normal(0, 1, m))[:, None] * np.sqrt([1 - pos, pos])
    out += .65 * circ(hit, lambda y: band(y, 2600, 11500))
    gurgle = flutter(rng, n, .3, 3, SR, .7)[:, None]
    out += .55 * drops(rng, n, SR, 150, 260, 1500) * gurgle
    hp = lambda y, lo, hi: circ(y, lambda z: band(z, lo, hi))
    out += .34 * hp(font_loop(sf, 4, 122, [(60, 100), (55, 90)], 13, n), 180, 9000)     # Stream
    out += .10 * hp(font_loop(sf, 5, 122, [(60, 90)], 13, n), 200, 7000) * gurgle        # Bubbles
    out += .14 * hp(font_loop(sf, 0, 122, [(60, 100)], 13, n), 300, 9000)                # Seashore
    out = hp(out, 45, 14000)
    out = out / np.abs(out).max() * 1.7
    return limit(out, 1.0) * db(-3.1)

def make_splash():
    rng = np.random.default_rng(5); sr = 44100; n = int(1.15 * sr); t = np.arange(n) / sr
    out = np.zeros((n, 2)); atk = np.minimum(1, t / .0012)
    for c in (0, 1):
        nz = lambda lo, hi: band(rng.normal(0, 1, n + sr), lo, hi, sr=sr)[sr:]
        unit = lambda y: y / y.std()
        out[:, c] += 1.25 * unit(nz(300, 2600)) * atk * np.exp(-t / .030)                     # flat slap
        out[:, c] += .75 * unit(nz(90, 420)) * atk * np.exp(-t / .065)                        # push of water under the board
        out[:, c] += .95 * unit(nz(1500, 9000)) * np.minimum(1, t / .004) * np.exp(-t / .085)  # burst
        wob = np.exp(.45 * unit(nz(None, 30)))                                                # broken-up spray falling back
        rise = np.minimum(1, t / .035)
        out[:, c] += .42 * unit(nz(2200, 12000)) * rise * np.exp(-t / .21) * wob
        out[:, c] += .30 * unit(nz(600, 3500)) * rise * np.exp(-t / .33) * wob
    body = .9 * np.sin(2 * np.pi * (78 * t + 90 * .045 * (1 - np.exp(-t / .045)))) * atk * np.exp(-t / .05)
    out += body[:, None]
    for a in .06 + rng.exponential(.24, 60):                                                  # late flecks
        if a > .95: continue
        i = int(a * sr); m = int(rng.uniform(.004, .018) * sr); e = np.exp(-np.arange(m) / (m / 4)); p = rng.uniform(.1, .9)
        out[i:i + m] += (.42 * np.exp(-a / .35) * rng.lognormal(-.3, .5) * e * np.diff(rng.normal(0, .7, m + 1)))[:, None] * np.sqrt([1 - p, p])
    when = np.sort(.07 + rng.uniform(0, .6, 16))
    out += .42 * drops(rng, n, sr, 16, 420, 1700, when) * np.exp(-t / .35)[:, None]
    fade = np.clip((n - np.arange(n)) / (.25 * sr), 0, 1) ** 2
    out = band(out, 45, 13000, sr=sr)
    out = np.tanh(out / np.abs(out).max() * 1.5) * fade[:, None]
    return out / np.abs(out).max() * db(-3.05)

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('soundfont'); ap.add_argument('out'); ap.add_argument('--stems'); ap.add_argument('--only')
    a = ap.parse_args()
    if a.only in (None, 'song'): save(a.out + '/ukulele_loop.wav', make_song(a.soundfont, a.stems), SR)
    if a.only in (None, 'slide'): save(a.out + '/surf_slide_loop.wav', make_slide(a.soundfont), SR)
    if a.only in (None, 'splash'): save(a.out + '/splash.wav', make_splash(), 44100)
