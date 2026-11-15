#!/usr/bin/env python3 -I
"""Analyse a raw s16le recording of a steady tone (from `parec ... --raw`).

    analyze-tone.py FILE.raw CHANNELS        e.g. mon.raw 2 (xios.monitor) or mic.raw 1 (xios_mic)

Prints duration, RMS, peak frequency, tone-to-other ratio, and, for a phase-continuous
tone such as `audio-probe play`, phase jumps and amplitude dips (= dropouts)."""
import sys
import numpy as np

name, ch = sys.argv[1], int(sys.argv[2])
x = np.fromfile(name, dtype='<i2').astype(float) / 32768
if ch > 1:
    x = x.reshape(-1, ch)[:, 0]
n = len(x)
print(f"{name}: {n / 48000:.2f}s rms={np.sqrt((x ** 2).mean()):.4f} maxabs={abs(x).max():.3f}")
seg = x[n // 4:] if n > 9600 else x
sp = np.abs(np.fft.rfft(seg * np.hanning(len(seg))))
f = np.fft.rfftfreq(len(seg), 1 / 48000)
pk = f[sp.argmax()]
band = abs(f - pk) < 30
print(f"peak {pk:.1f} Hz, tone/other {10 * np.log10((sp[band] ** 2).sum() / max((sp[~band & (f > 50)] ** 2).sum(), 1e-12)):.1f} dB")
if n > 8000:
    X = np.fft.fft(x)
    h = np.zeros(n)
    h[0] = 1
    h[1:n // 2] = 2
    if n % 2 == 0:
        h[n // 2] = 1
    a = np.fft.ifft(X * h)
    ph = np.unwrap(np.angle(a))
    t = np.arange(n)
    p = np.polyfit(t[1000:-1000], ph[1000:-1000], 1)
    res = (ph - np.polyval(p, t))[2000:-2000]
    print(f"phase jumps >0.2 rad: {(abs(np.diff(res)) > 0.2).sum()}   amplitude dips <75%: {(abs(a)[2000:-2000] < 0.75 * np.median(abs(a))).sum()}")
