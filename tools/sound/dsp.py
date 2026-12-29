"""Building blocks for the sound makers: noise, filters, envelopes, struck bodies, rooms, loops. Every maker gets its own seeded
random numbers, so the same script gives the same sound again."""
import zlib

import numpy as np
from scipy import signal

RATE = 44100


def rng_of(name):
    return np.random.default_rng(zlib.crc32(name.encode()))


def samples(seconds):
    return int(round(seconds * RATE))


def times(seconds):
    return np.arange(samples(seconds)) / RATE


def noise(rng, seconds):
    return rng.standard_normal(samples(seconds))


def coloured(rng, seconds, slope):
    """Noise that falls by `slope` dB per octave above 40 Hz: 3 is pink, 6 is brown."""
    n = samples(seconds)
    spectrum = np.fft.rfft(rng.standard_normal(n))
    f = np.maximum(np.fft.rfftfreq(n, 1 / RATE), 40.0)
    x = np.fft.irfft(spectrum * (f / 40.0) ** (-slope / 6.02), n)
    return x / x.std()


def low(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, "low", fs=RATE, output="sos"), x)


def high(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, "high", fs=RATE, output="sos"), x)


def band(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], "band", fs=RATE, output="sos"), x)


def swept(x, centre, width):
    """Band-pass with a moving centre (Hz per sample, or a number) and a width in octaves. Overlapping short pieces, no steps."""
    n = len(x)
    centre = np.broadcast_to(np.asarray(centre, float), (n,))
    size, hop = 1024, 256
    window = signal.windows.hann(size, sym=False)
    padded = np.concatenate([np.zeros(size), x, np.zeros(2 * size)])
    out = np.zeros(len(padded))
    f = np.maximum(np.fft.rfftfreq(size, 1 / RATE), 1.0)
    for at in range(0, n + size, hop):
        c = centre[min(max(at - size // 2, 0), n - 1)]
        shape = np.exp(-0.5 * (np.log2(f / c) / (width / 2)) ** 2)
        out[at:at + size] += np.fft.irfft(np.fft.rfft(padded[at:at + size] * window) * shape) * window
    return out[size:size + n] / 1.5


def slow(rng, seconds, hz, least=0.0, most=1.0):
    """A smooth random curve that changes about `hz` times a second. Its end meets its start, so loops may use it."""
    n = samples(seconds)
    count = max(int(round(seconds * hz)), 3)
    points = rng.random(count)
    x = np.arange(n) / n * count
    i = x.astype(int)
    f = x - i
    f = f * f * (3 - 2 * f)
    return least + (most - least) * (points[i % count] * (1 - f) + points[(i + 1) % count] * f)


def rise_fall(seconds, rise, fall, curve=4.0):
    """0 to 1 in `rise` seconds, then an exponential fall that reaches zero at the end."""
    t = times(seconds)
    up = np.clip(t / max(rise, 1e-4), 0, 1)
    up = up * up * (3 - 2 * up)
    down = np.exp(-np.maximum(t - rise, 0) * curve / fall)
    return up * down * edge(len(t), 0, min(0.05, seconds / 4))


def edge(n, first, last):
    """Straight gain with soft ends (seconds)."""
    g = np.ones(n)
    a, b = samples(first), samples(last)
    if a: g[:a] *= 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / a)
    if b: g[-b:] *= 0.5 + 0.5 * np.cos(np.pi * (np.arange(b) + 1) / b)
    return g


def struck(seconds, modes, contact=0.0005):
    """A body that rings after a knock: modes are (Hz, seconds to fall by 60 dB, amount). A longer contact is a softer knock."""
    t = times(seconds)
    out = np.zeros(len(t))
    for hz, ring, amount in modes:
        if hz < RATE * 0.45: out += amount * np.sin(2 * np.pi * hz * t) * np.exp(-6.91 * t / ring)
    knock = np.sin(np.pi * np.linspace(0, 1, max(samples(contact), 3)))
    return signal.fftconvolve(out, knock / knock.sum())[: len(t)]


def grains(rng, seconds, density, lo, hi, short=(0.001, 0.006), loud=1.6):
    """Many tiny breaks: `density` is grains per second for every sample (a curve). Sizes are spread widely, as in real gravel and leaves."""
    n = samples(seconds)
    density = np.broadcast_to(np.asarray(density, float), (n,))
    out = np.zeros(n + samples(0.05))
    for at in np.flatnonzero(rng.random(n) < density / RATE):
        size = samples(rng.uniform(*short))
        hz = lo * (hi / lo) ** rng.random()
        t = np.arange(size * 4) / RATE
        grain = np.sin(2 * np.pi * hz * t + rng.uniform(0, 6.28)) * np.exp(-t / (size / RATE)) + 0.5 * rng.standard_normal(len(t)) * np.exp(-2 * t / (size / RATE))
        end = min(at + len(grain), len(out))
        out[at:end] += grain[: end - at] * rng.random() ** loud
    return out[:n]


def room(rng, seconds, bright=5000.0, early=0.012):
    """The answer of a place that rings for `seconds` (60 dB), brighter sounds dying sooner. Stereo."""
    n = samples(seconds)
    t = np.arange(n) / RATE
    sides = []
    for _ in range(2):
        x = np.zeros(n)
        for hz_low, hz_high, share in ((90, 500, 1.0), (500, 2000, 0.8), (2000, bright, 0.45)):
            x += band(rng.standard_normal(n), hz_low, hz_high) * np.exp(-6.91 * t / (seconds * share))
        sides.append(x * np.clip(t / early, 0, 1))
    out = np.array(sides).T
    return out / np.sqrt((out ** 2).sum(0).mean())


def in_room(x, answer, wet):
    x = np.atleast_2d(x.T).T
    left, right = x[:, 0], x[:, -1]
    tail = np.stack([signal.fftconvolve(left, answer[:, 0]), signal.fftconvolve(right, answer[:, 1])], 1)
    dry = np.zeros_like(tail)
    dry[: len(x)] = np.stack([left, right], 1)
    return dry + wet * tail


def add(out, x, at, gain=1.0):
    i = samples(at)
    end = min(i + len(x), len(out))
    if end > i: out[i:end] += gain * x[: end - i]


def add_round(out, x, at, gain=1.0):
    """Adds into a loop: what runs over the end comes in at the start."""
    index = (samples(at) + np.arange(len(x))) % len(out)
    np.add.at(out, index, gain * x)


def loop(x, seam):
    """Lays the last `seam` seconds over the start with equal power, so the end runs on into the beginning."""
    n = samples(seam)
    ramp = np.linspace(0, np.pi / 2, n)
    if x.ndim == 2: ramp = ramp[:, None]
    head = x[:n] * np.sin(ramp) + x[-n:] * np.cos(ramp)
    return np.concatenate([head, x[n:-n]])


def soften(x, drive=1.0):
    return np.tanh(x * drive) / drive
