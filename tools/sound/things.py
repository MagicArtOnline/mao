"""Things in the hand and the bag: taking one up, cutting a plant, the bag that receives it and is opened, and the spade in the ground."""
import numpy as np

from dsp import add, band, coloured, edge, grains, low, noise, rise_fall, samples, slow, struck, swept, times
from hits import earth
from steps import cloth, weight


def leather(rng, seconds, folds):
    """Stiffer than cloth: lower, and it creaks where it bends."""
    out = 0.8 * low(cloth(rng, seconds, folds), 3200)
    t = times(0.09)
    for _ in range(folds):
        hz = rng.uniform(190, 330)
        creak = np.sin(2 * np.pi * (hz * t + hz * 1.6 * t * t)) * (np.sin(2 * np.pi * 47 * t) > 0) * np.sin(np.pi * t / 0.09) ** 2
        add(out, low(creak, 1800), rng.uniform(0.0, max(seconds - 0.14, 0.01)), 0.035)
    return out


def take(rng):
    """Fingers close round something that lies on the ground: a short scrape, grit, and it comes free."""
    seconds = 0.34
    grip = rise_fall(seconds, 0.035, 0.11)
    out = 0.8 * band(noise(rng, seconds), 500, 3600) * grip * slow(rng, seconds, 48, 0.25, 1.0)
    out += 0.5 * grains(rng, seconds, 620 * grip, 900, 4800)
    add(out, weight(rng, 0.2, 128, 0.04), 0.015, 0.5)
    return out * edge(len(out), 0.004, 0.06)


def take_plant(rng):
    """Leaves are gathered in the hand, the stem gives way, and the leaves follow."""
    seconds = 0.5
    t = times(seconds)
    rustle = rise_fall(seconds, 0.05, 0.16) + np.exp(-((t - 0.25) / 0.06) ** 2)
    out = 0.55 * band(noise(rng, seconds), 1500, 7000) * rustle * slow(rng, seconds, 42, 0.2, 1.0) + 0.35 * grains(rng, seconds, 900 * rustle, 1800, 7000)
    snap = struck(0.09, [(rng.uniform(820, 980), 0.030, 1.0), (rng.uniform(1700, 2000), 0.022, 0.7), (3300, 0.014, 0.4)], 0.0006)
    add(out, snap, 0.17, 1.1)
    return out * edge(len(out), 0.01, 0.08)


def stow(rng):
    """Something slides into the bag and settles against what is in it."""
    out = leather(rng, 0.36, 3)
    out += 0.4 * low(noise(rng, 0.36), 700) * rise_fall(0.36, 0.03, 0.12)
    add(out, weight(rng, 0.22, 96, 0.05), 0.12, 0.55)
    return out * edge(len(out), 0.006, 0.08)


def bag_open(rng):
    """The strap is pulled through its buckle, the flap goes over and lies down."""
    seconds = 0.62
    out = np.zeros(samples(seconds))
    strap = swept(coloured(rng, 0.2, 3.0), 900 + 900 * times(0.2) / 0.2, 1.4) * rise_fall(0.2, 0.05, 0.13)
    add(out, strap / np.abs(strap).max(), 0, 0.45)
    add(out, struck(0.12, [(1480, 0.07, 1.0), (2630, 0.05, 0.6), (4120, 0.03, 0.3)], 0.0012), 0.12, 0.13)
    flap = leather(rng, 0.42, 4)
    add(out, flap / np.abs(flap).max(), 0.17, 0.9)
    add(out, low(noise(rng, 0.2), 480) * rise_fall(0.2, 0.004, 0.07), 0.38, 0.35)
    return out * edge(len(out), 0.006, 0.09)


def spade_dig(rng):
    """The blade bites, grit runs along the iron, and the earth it lifts falls off it."""
    out = np.zeros(samples(0.95))
    bite = rise_fall(0.22, 0.006, 0.075)
    iron = struck(0.4, [(hz * rng.uniform(0.98, 1.02), ring, a) for hz, ring, a in ((742, 0.13, 0.5), (1390, 0.10, 0.45), (2480, 0.07, 0.25))], 0.0022)
    add(out, 0.9 * band(noise(rng, 0.22), 900, 5200) * bite * slow(rng, 0.22, 60, 0.3, 1.0) + 0.7 * grains(rng, 0.22, 1500 * bite, 1400, 6000), 0)
    add(out, iron, 0.004, 0.22)
    add(out, weight(rng, 0.3, 84, 0.06), 0.006, 0.9)
    clods = earth(rng, False)
    add(out, clods / np.abs(clods).max(), 0.15, 0.8)
    return out * edge(len(out), 0.002, 0.09)


def spade_fill(rng):
    """Earth slides off the blade, and the back of it pats the place twice."""
    out = np.zeros(samples(1.0))
    clods = earth(rng, True)
    add(out, clods / np.abs(clods).max(), 0, 0.8)
    for at, gain in ((0.50, 0.6), (0.69, 0.42)):
        add(out, weight(rng, 0.25, 104, 0.05), at, gain)
        add(out, struck(0.2, [(690 * rng.uniform(0.97, 1.03), 0.06, 0.5), (1310, 0.045, 0.3)], 0.004), at, 0.16 * gain)
        add(out, band(noise(rng, 0.1), 300, 1900) * rise_fall(0.1, 0.003, 0.035), at, 0.5 * gain)
    return out * edge(len(out), 0.003, 0.09)


def make(put):
    for i in range(3):
        put.effect(f"take_{i + 1}", take)
        put.effect(f"take_plant_{i + 1}", take_plant)
        put.effect(f"stow_{i + 1}", stow)
        put.effect(f"dig_{i + 1}", spade_dig)
        put.effect(f"fill_{i + 1}", spade_fill)
    for i in range(2): put.effect(f"bag_open_{i + 1}", bag_open)
