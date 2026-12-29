"""The menus: small things of wood, paper and air. Nothing that beeps."""
import numpy as np

from dsp import add, band, coloured, edge, in_room, low, noise, rise_fall, room, samples, slow, struck, swept, times


def tap(rng, hz, seconds=0.16, soft=0.0022):
    modes = [(hz * k * rng.uniform(0.985, 1.015), ring, a) for k, ring, a in ((1, 0.042, 1.0), (1.58, 0.034, 0.55), (2.41, 0.028, 0.45), (4.1, 0.018, 0.2))]
    out = struck(seconds, modes, soft)
    out += 0.30 * band(noise(rng, seconds), 500, 3200) * rise_fall(seconds, 0.001, 0.014)
    return out * edge(len(out), 0.001, 0.05)


def paper(rng, seconds, up):
    t = times(seconds) / seconds
    way = t if up else 1 - t
    x = swept(coloured(rng, seconds, 1.5), 900 * 3.2 ** way, 1.6) * np.sin(np.pi * t ** (0.6 if up else 0.8)) ** 1.5
    return x * slow(rng, seconds, 30, 0.5, 1.0)


def with_tap(rng, up):
    out = np.zeros(samples(0.42))
    add(out, paper(rng, 0.34, up), 0, 0.9)
    add(out, tap(rng, 330 if up else 262), 0.02 if up else 0.2, 0.35)
    return out


def saved(rng):
    """Two warm notes on a wooden bar, a fifth apart."""
    out = np.zeros(samples(1.3))
    for at, hz, gain in ((0.0, 330, 0.8), (0.13, 495, 1.0)):
        add(out, struck(1.1, [(hz, 0.75, 1.0), (hz * 3.98, 0.16, 0.12), (hz * 9.1, 0.05, 0.03)], 0.0028), at, gain)
    return in_room(out * edge(len(out), 0.002, 0.2), room(rng, 0.8, 4000), 0.25).mean(1)


def error(rng):
    """A knuckle on thick wood, twice, low."""
    out = np.zeros(samples(0.4))
    for at, gain in ((0.0, 1.0), (0.12, 0.7)): add(out, struck(0.25, [(138, 0.12, 1.0), (221, 0.08, 0.6), (415, 0.04, 0.2)], 0.004), at, gain)
    return low(out, 1200) * edge(len(out), 0.002, 0.08)


def make(put):
    for i in range(3):
        put.effect(f"ui_hover_{i + 1}", lambda rng: tap(rng, 590, 0.10, 0.003))
        put.effect(f"ui_press_{i + 1}", lambda rng: tap(rng, 392))
    put.effect("ui_open", lambda rng: with_tap(rng, True))
    put.effect("ui_close", lambda rng: with_tap(rng, False))
    put.effect("ui_save", saved)
    put.effect("ui_error", error)
