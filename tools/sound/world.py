"""The open air: wind near the ground and up high, leaves, night insects, a few birds, an old hut."""
import numpy as np

from dsp import add, add_round, band, coloured, edge, grains, high, in_room, low, noise, rise_fall, room, samples, slow, struck, swept, times

SEAM = 3.0


def wind(rng, seconds, high_up):
    """Two sides of air. Both follow the same gusts, each a little in its own way. High up the edges of rock and ear whistle softly."""
    total = seconds + SEAM
    gust = slow(rng, total, 0.32) * 0.6 + slow(rng, total, 0.9) * 0.4
    sides = []
    for _ in range(2):
        own = np.clip(gust + 0.25 * (slow(rng, total, 0.7) - 0.5), 0.02, 1.2)
        x = 1.0 * swept(coloured(rng, total, 3.5), 170 + (560 if high_up else 300) * own, 2.4) * (0.35 + 0.9 * own)
        x += 0.35 * swept(noise(rng, total), 700 + 1500 * own, 1.6) * own ** 2 * (0.9 if high_up else 0.35)
        if high_up:
            for hz in (470, 690): x += 0.20 * swept(noise(rng, total), hz * (0.85 + 0.4 * own), 0.16) * np.clip(own - 0.35, 0, 1) ** 1.3 * 2.2
        sides.append(high(x, 45))
    return np.stack(sides, 1)


def leaves(rng, seconds=18.0):
    total = seconds + SEAM
    gust = slow(rng, total, 0.4) ** 1.5
    sides = []
    for _ in range(2):
        own = np.clip(gust + 0.2 * (slow(rng, total, 1.2) - 0.5), 0.03, 1.0)
        x = band(noise(rng, total), 1800, 8200) * own * slow(rng, total, 12, 0.5, 1.0)
        sides.append(x + 0.5 * grains(rng, total, 260 * own, 2200, 7500, (0.0008, 0.003)))
    return np.stack(sides, 1)


def insects(rng, seconds=20.0):
    """Field crickets: each its own pitch, its own song of three or four pulses, its own place. Far ones melt into a shimmer."""
    n = samples(seconds)
    out = np.zeros((n, 2))
    for i in range(11):
        far = (i / 11) ** 0.7
        hz = rng.uniform(3900, 4900)
        pulses = int(rng.integers(3, 5))
        every = seconds / round(seconds / rng.uniform(0.42, 0.95))
        pulse = times(0.017)
        song = np.zeros(samples(0.12))
        for k in range(pulses): add(song, np.sin(2 * np.pi * hz * (1 - 0.012 * pulse / 0.017) * pulse) * np.sin(np.pi * pulse / 0.017) ** 1.3, 0.026 * k, 0.55 + 0.45 * k / pulses)
        rest = slow(rng, seconds, 0.12)
        pan = rng.uniform(0.05, 0.95)
        at, offset = 0.0, rng.uniform(0, every)
        while at < seconds - every / 2:
            if rest[min(samples(at), n - 1)] > 0.22:
                gain = (1.0 - 0.85 * far) * rng.uniform(0.75, 1.0)
                add_round(out[:, 0], song, at + offset + rng.uniform(0, 0.012), gain * np.cos(pan * np.pi / 2))
                add_round(out[:, 1], song, at + offset + rng.uniform(0, 0.012), gain * np.sin(pan * np.pi / 2))
            at += every
    answer = room(rng, 0.7, 7000)
    for side in (0, 1):  # the room is added on a ring, so the loop stays round
        wet = np.fft.irfft(np.fft.rfft(out[:, side]) * np.fft.rfft(np.pad(answer[:, side], (0, n - len(answer)))), n)
        out[:, side] = out[:, side] + 0.55 * wet
    return out


def tit(rng):
    """Two clear notes, high and low, said a few times over."""
    out = np.zeros(samples(2.4))
    first = rng.uniform(4300, 5000)
    at = 0.03
    for _ in range(int(rng.integers(3, 6))):
        for hz, long in ((first, 0.13), (first * 0.79, 0.17)):
            t = times(long)
            bend = hz * (1 + 0.012 * np.sin(np.pi * t / long))
            add(out, np.sin(2 * np.pi * np.cumsum(bend) / 44100) * np.sin(np.pi * t / long) ** 0.7 * (1 + 0.15 * np.sin(2 * np.pi * 85 * t)), at, 0.8 if hz == first else 0.65)
            at += long + 0.035
    return in_room(out, room(rng, 0.9, 7000), 0.28).mean(1)


def owl(rng):
    """A far hoot, a rest, then a long one that trembles."""
    out = np.zeros(samples(4.6))
    base = rng.uniform(690, 760)
    for at, long, tremble in ((0.05, 0.75, 0), (2.3, 0.18, 0), (2.7, 1.35, 1)):
        t = times(long)
        hz = base * (1 + 0.06 * np.sin(np.pi * np.clip(t / long, 0, 1)) - 0.05 * t / long)
        shape = np.sin(np.pi * (t / long) ** 0.7) ** 0.8 * (1 - 0.45 * tremble * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * t)))
        phase = 2 * np.pi * np.cumsum(hz) / 44100
        add(out, (np.sin(phase) + 0.10 * np.sin(2 * phase) + 0.06 * band(noise(rng, long), 500, 1100)) * shape, at)
    return in_room(out, room(rng, 1.8, 2500), 0.5).mean(1)


def creak(rng):
    """Old wood that gives a little: it sticks and slips, faster and slower, and the boards answer."""
    seconds = rng.uniform(0.7, 1.2)
    t = times(seconds)
    rate = 34 + 46 * np.sin(np.pi * t / seconds) * slow(rng, seconds, 5, 0.6, 1.0)
    rate *= np.repeat(rng.uniform(0.55, 1.6, len(t) // 700 + 1), 700)[: len(t)]  # wood does not keep time
    phase = np.cumsum(rate) / 44100
    ticks = np.diff(np.floor(phase), prepend=0) > 0
    pushes = ticks * rng.uniform(0.4, 1.0, len(t))
    body = struck(0.09, [(hz * rng.uniform(0.95, 1.05), ring, a) for hz, ring, a in ((410, 0.05, 1.0), (730, 0.045, 0.8), (1180, 0.03, 0.5), (1900, 0.02, 0.25))], 0.001)
    return np.convolve(pushes, body)[: len(t)] * np.sin(np.pi * t / seconds) ** 0.6


def make(put):
    put.bed("wind_low", lambda rng: wind(rng, 26.0, False), SEAM)
    put.bed("wind_high", lambda rng: wind(rng, 26.0, True), SEAM)
    put.bed("leaves", leaves, SEAM)
    put.bed("insects", insects)
    for i in range(3):
        put.effect(f"bird_tit_{i + 1}", tit)
        put.effect(f"hut_creak_{i + 1}", creak)
    for i in range(2): put.long_effect(f"bird_owl_{i + 1}", owl)
