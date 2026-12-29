"""What the game tells the player: something found, a great place, a new level; and the pages it is written on. The pitches are those of
mana (magic.py), the small things are the wood and paper of the menus (interface.py). Told quietly: no brass, no fanfare, no melody."""
import numpy as np

from dsp import add, coloured, edge, grains, high, in_room, low, rise_fall, room, samples, slow, struck, swept, times
from magic import A, glass


def spread(out, x, at, gain, side):
    """side: -1 left, 0 the middle, 1 right."""
    for i, s in ((0, -1), (1, 1)): add(out[:, i], x, at, gain * (0.6 + 0.25 * s * side))


def breath_of_air(rng, seconds, rise):
    """A wide soft wind that opens and is gone."""
    t = times(seconds) / seconds
    return swept(coloured(rng, seconds, 3.5), 260 * 4 ** np.sin(np.pi * np.clip(t * 1.3, 0, 1)), 1.8) * rise_fall(seconds, rise, seconds * 0.7, 3.5)


def found(rng):
    """A fingertip on a wooden bar, and one small clear voice that answers it."""
    out = np.zeros((samples(1.0), 2))
    hz = A * 3
    spread(out, struck(0.6, [(hz, 0.34, 1.0), (hz * 3.98, 0.07, 0.10)], 0.001), 0, 0.6, -0.2)
    spread(out, glass(rng, hz * 1.5, 0.85, rise_fall(0.85, 0.03, 0.75, 4.5)), 0.085, 0.5, 0.3)
    return in_room(out, room(rng, 0.9, 5000), 0.3)


def great_place(rng):
    """A view opens: air comes in, and under it a wide hollow fifth without a third, neither glad nor sad."""
    seconds = 3.0
    out = np.zeros((samples(seconds), 2))
    for side in (-1, 1): spread(out, breath_of_air(rng, 2.4, 0.5), 0, 1.1, side * 2)
    for i, (ratio, gain) in enumerate(((0.5, 0.75), (0.75, 0.7), (1.0, 0.6), (1.5, 0.38), (2.25, 0.2))):
        length = seconds - 0.09 * i
        spread(out, glass(rng, A * ratio, length, rise_fall(length, 0.38, 2.3, 4.0)), 0.09 * i, gain, (-1) ** i * 0.25 * i)
    return in_room(out, room(rng, 2.0, 3800), 0.55)


def level(rng):
    """Three clear voices, each taking its place above the last, over a low one that carries them."""
    seconds = 2.7
    out = np.zeros((samples(seconds), 2))
    spread(out, glass(rng, A * 0.5, seconds, rise_fall(seconds, 0.25, 2.2, 4.0)), 0, 0.5, 0)
    for i, (ratio, gain) in enumerate(((1.0, 0.6), (1.5, 0.6), (2.5, 0.42))):
        at = 0.10 + 0.21 * i
        spread(out, glass(rng, A * ratio, seconds - at, rise_fall(seconds - at, 0.05, 1.9, 4.5)), at, gain, (-0.5, 0.5, 0.0)[i])
        spread(out, struck(0.3, [(A * ratio * 2, 0.16, 1.0)], 0.001), at, 0.12, 0)
    return in_room(out, room(rng, 1.8, 4500), 0.45)


def page(rng):
    """One sheet: it is lifted with a small crackle, rushes over and lies down."""
    seconds = 0.44
    t = times(seconds)
    top = rng.uniform(0.17, 0.20)
    lift, over = np.exp(-((t - 0.05) / 0.022) ** 2), np.exp(-(np.abs(t - top) / np.where(t < top, 0.055, 0.075)) ** 2)
    rush = swept(coloured(rng, seconds, 3.0), 700 + 2300 * over, 1.3) * (0.3 * lift + over) * slow(rng, seconds, 60, 0.35, 1.0)
    out = rush / np.abs(rush).max()
    out += 0.30 * high(grains(rng, seconds, 700 * lift + 220 * over, 1500, 5000), 1000)
    flat = coloured(rng, 0.11, 4.5) * rise_fall(0.11, 0.004, 0.06)
    add(out, flat / np.abs(flat).max(), top + 0.11, 0.38)
    return low(out, 6500) * edge(len(out), 0.01, 0.06)


def make(put):
    put.effect("found", found)
    put.long_effect("great_place", great_place)
    put.long_effect("level", level)
    for i in range(3): put.effect(f"page_{i + 1}", page)
