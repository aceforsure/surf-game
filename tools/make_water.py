#!/usr/bin/env python3
"""Builds Surfside's water sounds from two CC0 field recordings (see audio/CREDITS.txt).

Usage: python3 make_water.py [out_dir] [blanket_clone] [soundfont] [work_dir]
Needs numpy, scipy, ffmpeg, git, fluidsynth. Output is deterministic.
"""
import os, subprocess, sys
import numpy as np
from scipy import signal as S
from scipy.io import wavfile

HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = sys.argv[1:] + [None] * 4
OUT = ARGS[0] or os.path.join(HERE, "..", "audio")
CLONE = ARGS[1] or "/tmp/ext/blanket"
SF2 = ARGS[2] or "/tmp/ext/gu/GeneralUser-GS.sf2"
WORK = ARGS[3] or "/tmp/water_work"
SRC_SR = 44100
LOOP_SR = 32000
os.makedirs(WORK, exist_ok=True)


def db(x):
    return 10 ** (x / 20)


def source(name):
    """Decode one recording from the git clone to a float stereo array."""
    ogg, wav = (os.path.join(WORK, "src_%s.%s" % (name, e)) for e in ("ogg", "wav"))
    with open(ogg, "wb") as f:
        subprocess.run(["git", "-C", CLONE, "show", "HEAD:data/resources/sounds/%s.ogg" % name], stdout=f, check=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", ogg, "-ac", "2", "-ar", str(SRC_SR), "-c:a", "pcm_f32le", wav], check=True)
    x = wavfile.read(wav)[1].astype(float)
    return S.sosfiltfilt(S.butter(3, 90, "hp", fs=SRC_SR, output="sos"), x, axis=0)


def speed(x, rate, sr):
    """Play x (44.1 kHz) at `rate` speed and return it at sample rate sr."""
    up, down = int(round(sr / 100)), int(round(SRC_SR * rate / 100))
    return S.resample_poly(x, up, down, axis=0)


def lift_detail(x, sr, amount, floor=-9, ceil=5):
    """Push steady background hiss down and keep drops and bubbles, smoothly."""
    n = 1024
    f, t, Z = S.stft(x, sr, nperseg=n, noverlap=n * 3 // 4, axis=0)   # f, ch, t
    m = np.abs(Z).mean(1)
    k = np.outer(np.hanning(7)[1:-1], np.hanning(7)[1:-1])
    m = S.convolve2d(m, k / k.sum(), mode="same", boundary="symm")
    g = (m / (np.median(m, axis=1, keepdims=True) + 1e-12)) ** amount
    g = np.clip(g, db(floor), db(ceil))
    y = S.istft(Z * g[:, None, :], sr, nperseg=n, noverlap=n * 3 // 4, time_axis=-1, freq_axis=0)[1].T
    return y[:len(x)]


def ring(x, n, fade, turn):
    """Seamless n-sample ring: equal-power crossfade of the tail, then rotate so
    the joins of different layers never fall at the same moment."""
    assert len(x) >= n + fade, (len(x), n + fade)
    y = x[:n].copy()
    w = np.sin(np.linspace(0, np.pi / 2, fade))[:, None]
    y[:fade] = y[:fade] * w + x[n:n + fade] * np.sqrt(1 - w ** 2)
    return np.roll(y, int(turn * n), axis=0)


def ring_smooth(v, width):
    """Circular smoothing of a 1-D control signal."""
    k = np.zeros(len(v)); h = np.hanning(width); k[:width] = h / h.sum()
    return np.fft.irfft(np.fft.rfft(v) * np.fft.rfft(np.roll(k, -(width // 2))), len(v))


def ring_level(x, sr, strength, window=.12):
    """Circular levelling so that no single splash sticks out."""
    e = np.sqrt(np.maximum(ring_smooth((x ** 2).mean(1), int(window * sr)), 1e-14))
    g = (np.median(e) / e) ** strength
    return x * ring_smooth(g, int(.03 * sr))[:, None]


def shape(x, sr, points):
    """Circular EQ that steers the 1/2-octave spectrum onto a target curve.
    points = [(Hz, dB power density)], interpolated over log frequency."""
    n = len(x); X = np.fft.rfft(x, axis=0); f = np.fft.rfftfreq(n, 1 / sr)
    P = (np.abs(X) ** 2).mean(1); c = np.geomspace(60, sr / 2 * .98, 60)
    band = np.array([P[(f > a / 2 ** .25) & (f < a * 2 ** .25)].mean() for a in c])
    want = np.interp(np.log(c), np.log([p[0] for p in points]), [p[1] for p in points])
    g = want - 10 * np.log10(band); g -= g[(c > 200) & (c < 1800)].mean()
    G = np.interp(np.log(np.maximum(f, 1)), np.log(c), np.clip(g, -70, 14))
    G[f < 60] -= 40
    return np.fft.irfft(X * db(G)[:, None], n, axis=0)


def unit(x):
    return x / np.sqrt((x ** 2).mean())


def limit(x, sr, peak):
    """Peak limiter with a smooth gain curve (circular, so loops stay seamless)."""
    from scipy.ndimage import maximum_filter1d
    w = int(.012 * sr)
    need = np.minimum(1, peak / maximum_filter1d(np.abs(x).max(1) + 1e-12, 2 * w + 1, mode="wrap"))
    return x * ring_smooth(need, w)[:, None]


def save(name, x, sr):
    wavfile.write(os.path.join(OUT, name), sr, np.round(np.clip(x, -1, 1) * 32767).astype(np.int16))
    print("%s %.2f s peak %.1f rms %.1f" % (name, len(x) / sr, 20 * np.log10(np.abs(x).max()), 10 * np.log10((x ** 2).mean())))


def layer(src, start, rate, n, turn, detail=0.0, fade_s=1.5, swap=False):
    fade = int(fade_s * LOOP_SR)
    need = int(((n + fade) / LOOP_SR + .2) * rate * SRC_SR); a = int(start * SRC_SR)
    x = speed(src[a:a + need], rate, LOOP_SR)
    if detail:
        x = lift_detail(x, LOOP_SR, detail)
    if swap:
        x = x[:, ::-1]
    return unit(ring(x, n, fade, turn))


def sway(n, cycles, phase, depth_db):
    t = np.arange(n) / n
    return db(depth_db * np.sin(2 * np.pi * (cycles * t + phase)))[:, None]


def finish_loop(x, rms_db=-21, peak_db=-6):
    for _ in range(4):
        x = limit(unit(x) * db(rms_db), LOOP_SR, db(peak_db - .1))
    return x


def boat_stereo(boat, start, other):
    """The boat recording is mono: pair two moments of it for a wide wash."""
    n = min(len(boat) - int(max(start, other) * SRC_SR), int(21 * SRC_SR))
    a, b = (boat[int(s * SRC_SR):int(s * SRC_SR) + n, 0] for s in (start, other))
    return np.stack([a + .45 * b, b + .45 * a], 1)


def slide(stream, boat):
    n = int(13 * LOOP_SR)
    wash = [layer(stream, 8, .5, n, .13), layer(stream, 61, .62, n, .47, swap=True)]
    lap = ring_level(layer(boat_stereo(boat, 1.0, 20.5), 0, .85, n, .71), LOOP_SR, .75, .3)
    trick = [layer(stream, 97, .72, n, .29, detail=.9), layer(stream, 30, .85, n, .88, detail=.9, swap=True)]
    x = .50 * unit(wash[0] * sway(n, 2, .1, 1.2) + wash[1] * sway(n, 3, .6, 1.2))
    x = x + .42 * unit(lap) * sway(n, 1, .3, 1.0)
    x = x + 1.0 * unit(trick[0] * sway(n, 2, .65, 1.5) + trick[1] * sway(n, 3, .15, 1.5))
    x = shape(x, LOOP_SR, [(60, -30), (110, -12), (170, -2), (300, 0), (700, -2), (1200, -4.5), (1800, -8),
                           (2800, -14), (4000, -20.5), (6000, -32), (9000, -50), (16000, -75)])
    return finish_loop(ring_level(x, LOOP_SR, .5))


def carve(stream, boat):
    n = int(11 * LOOP_SR)
    a = layer(stream, 118, 1.0, n, .21, detail=1.1)
    b = layer(stream, 45, .8, n, .66, detail=1.1, swap=True)
    c = layer(stream, 75, 1.15, n, .91, detail=1.0)
    lap = ring_level(layer(boat_stereo(boat, 17.0, 3.5), 0, 1.0, n, .4), LOOP_SR, .65, .25)
    x = unit(a * sway(n, 3, .2, 1.5) + b * sway(n, 2, .7, 1.5) + .7 * c * sway(n, 4, .4, 1.5)) + .40 * unit(lap)
    x = shape(x, LOOP_SR, [(60, -45), (150, -20), (300, -6), (600, -1), (1100, 0), (2000, -3), (3000, -7),
                           (4200, -12.5), (6000, -21), (8000, -31), (11000, -46), (16000, -65)])
    return finish_loop(ring_level(x, LOOP_SR, .4))


def fade_edges(x, sr, a, b):
    i, o = int(a * sr), int(b * sr)
    x = x.copy(); x[:i] *= np.linspace(0, 1, i)[:, None]; x[-o:] *= (np.cos(np.linspace(0, np.pi, o))[:, None] + 1) / 2
    return x


def onset(src, sr, lo, hi, skip, rise=.006, after=.05):
    """Sample index of the clearest sudden water event in a band."""
    m = S.sosfiltfilt(S.butter(2, [lo, hi], "bp", fs=sr, output="sos"), src.mean(1))
    h = int(rise * sr); e = np.add.reduceat(m ** 2, np.arange(0, len(m), h))
    k = int(after / rise); c = np.concatenate([[0], np.cumsum(e)])
    i = np.arange(k, len(e) - k - 1)
    post, pre = c[i + k] - c[i], c[i] - c[i - k]
    score = post / (pre + np.median(e) * k)
    score *= np.sqrt(post)
    found = []
    for j in np.argsort(-score):
        p = i[j] * h
        if all(abs(p - q) > .5 * sr for q in found):
            found.append(p)
        if len(found) > skip:
            return found[skip]


def splash(stream, boat):
    sr, n = 44100, int(1.1 * 44100)
    t = np.arange(n)[:, None] / sr

    def grab(src, at, rate, lead=.004):
        a = int(at - lead * SRC_SR * rate)
        x = speed(src[a:a + int((n / sr + .1) * rate * SRC_SR)], rate, sr)[:n]
        return fade_edges(x, sr, .002, .1)

    # the plop: real single bubbles/drops from the stream, slowed until round
    lp = S.butter(2, 900, "lp", fs=sr, output="sos")
    plop = np.zeros((n, 2))
    for i, (rate, gain, delay) in enumerate([(.34, 1.0, 0), (.45, .6, .035), (.6, .35, .09)]):
        g = S.sosfilt(lp, grab(stream, onset(stream, SRC_SR, 500, 2500, i), rate), axis=0) * np.exp(-t / .10)
        g /= np.abs(g).max(); d = int(delay * sr)
        plop[d:] += gain * g[:n - d]
    # the wash: a wave slapping the boat, in two takes for left and right
    takes = [grab(boat, onset(boat, SRC_SR, 300, 3000, i, .02, .25), r)[:, 0] for i, r in ((0, .8), (1, .72))]
    wash = np.stack([takes[0] + .35 * takes[1], takes[1] + .35 * takes[0]], 1)
    e = np.sqrt(S.sosfiltfilt(S.butter(1, 9, "lp", fs=sr, output="sos"), (wash ** 2).mean(1)).clip(1e-9))[:, None]
    wash = unit(wash / e ** .8) * (1 - np.exp(-t / .012)) * (.75 * np.exp(-t / .16) + .25 * np.exp(-t / .38))
    wash = S.sosfilt(S.butter(2, [170, 2600], "bp", fs=sr, output="sos"), wash, axis=0)
    wash /= np.abs(wash).max()
    # falling drops in the tail
    a = int(97 * SRC_SR)
    drops = lift_detail(speed(stream[a:a + int(1.3 * SRC_SR)], .8, sr)[:n], sr, 1.2)
    drops = S.sosfilt(S.butter(2, [500, 4500], "bp", fs=sr, output="sos"), drops, axis=0) * (1 - np.exp(-t / .1)) * np.exp(-t / .33)
    drops /= np.abs(drops).max()
    x = .85 * plop + .75 * wash + .22 * drops
    x = S.sosfilt(S.butter(2, 5000, "lp", fs=sr, output="sos"), x, axis=0)
    x = np.tanh(1.2 * x / np.abs(x).max())
    lead = np.argmax(np.abs(x).max(1) > .05 * np.abs(x).max())
    x = np.concatenate([x[max(0, lead - 60):], np.zeros((max(0, lead - 60), 2))])
    x = fade_edges(x, sr, .0012, .3)
    return x / np.abs(x).max() * db(-5)


def flourish(program, notes, vel, path):
    """Render a few notes with fluidsynth through a tiny hand-written MIDI file."""
    ev = [(0, bytes([0xC0, program])), (0, bytes([0xB0, 91, 30]))]
    for at, note, dur in notes:
        ev += [(at, bytes([0x90, note, vel])), (at + dur, bytes([0x80, note, 0]))]
    ev.sort(key=lambda e: e[0]); trk, last = b"", 0
    for at, b in ev:            # 1 tick = 1 ms
        d = at - last; last = at
        trk += (bytes([0x80 | d >> 7]) if d > 127 else b"") + bytes([d & 127]) + b
    trk += b"\x00\xff\x2f\x00"
    mid = path[:-4] + ".mid"
    with open(mid, "wb") as f:  # 500 ticks per beat at the default 120 bpm, so 1 tick = 1 ms
        f.write(b"MThd" + (6).to_bytes(4, "big") + bytes([0, 0, 0, 1]) + (500).to_bytes(2, "big") + b"MTrk" + len(trk).to_bytes(4, "big") + trk)
    subprocess.run(["fluidsynth", "-ni", "-q", "-g", "0.6", "-r", "44100", "-F", path, SF2, mid], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    x = wavfile.read(path)[1].astype(float) / 32768
    return x


def boost(stream):
    sr, n = 44100, int(.9 * 44100)
    air = sum(unit(speed(stream[int(s * SRC_SR):int((s + 1.6) * SRC_SR)], r, sr)[:n + 4096]) for s, r in ((20, 1.0), (52, 1.3), (88, .8), (131, 1.1)))
    f, t, Z = S.stft(air, sr, nperseg=1024, noverlap=896, axis=0)
    white = Z / np.sqrt((np.abs(Z) ** 2).mean((1, 2), keepdims=True) + 1e-12)   # even out the recording's spectrum
    u = np.clip(t / .62, 0, 1)
    centre = 350 * (3400 / 350) ** (u ** .9)                                     # sweep 350 Hz -> 3.4 kHz
    mask = np.exp(-.5 * (np.log2(np.maximum(f, 20)[:, None] / centre[None]) / .55) ** 2)
    mask = mask / np.sqrt((mask ** 2).sum(0))
    y = S.istft(white * mask[:, None, :], sr, nperseg=1024, noverlap=896, time_axis=-1, freq_axis=0)[1].T[:n]
    T = np.arange(n)[:, None] / sr
    y *= np.minimum(1, T / .34) ** 1.3 * np.where(T > .36, np.exp(-(T - .36) / .15), 1)
    y /= np.abs(y).max()
    notes = [(45, 72, 200), (135, 76, 200), (225, 79, 420)]                      # C5 E5 G5
    mar = flourish(12, notes, 100, os.path.join(WORK, "marimba.wav"))
    pan = flourish(114, notes, 72, os.path.join(WORK, "steel.wav"))
    tune = np.zeros((n, 2))
    for src, g in ((mar, 1.0), (pan, .45)):
        k = min(n, len(src)); tune[:k] += g * src[:k] / np.abs(src).max()
    tune /= np.abs(tune).max()
    x = fade_edges(.62 * y + .72 * tune, sr, .003, .22)
    return x / np.abs(x).max() * db(-5)


CREDITS = """Surfside audio credits

Water sounds (surf_slide_loop.wav, surf_carve_loop.wav, splash.wav, and the
airy part of boost.wav) were made by tools/make_water.py from two field recordings,
both released under Creative Commons Zero (CC0 1.0, public domain dedication):

  "Boat" by Falcet      https://freesound.org/people/Falcet/sounds/439365/
                        (as edited by Porrumentzio for the Blanket app)
  "Stream" by gluckose  https://freesound.org/people/gluckose/sounds/333987/

Both were taken from the Blanket project, https://github.com/rafaelmardojai/blanket,
whose SOUNDS_LICENSING.md lists them as CC0.

The instruments in the song (ukulele_loop.wav) and the notes in boost.wav use the
GeneralUser GS SoundFont by S. Christian Collins,
https://schristiancollins.com/generaluser.php
"""

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    stream, boat = source("stream"), source("boat")
    save("surf_slide_loop.wav", slide(stream, boat), LOOP_SR)
    save("surf_carve_loop.wav", carve(stream, boat), LOOP_SR)
    save("splash.wav", splash(stream, boat), 44100)
    save("boost.wav", boost(stream), 44100)
    with open(os.path.join(OUT, "CREDITS.txt"), "w") as fh:
        fh.write(CREDITS)
