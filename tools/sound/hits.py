"""Things that fall, knock and roll. Each material is a set of modes: the pitches a lump of it rings at and how fast each dies."""
import numpy as np

from dsp import add, add_round, band, edge, grains, low, noise, rise_fall, samples, slow, struck, times
from steps import cloth, weight

# modes: Hz, seconds to fall by 60 dB, amount. click: the noise of the contact, its band and amount. thud: Hz, amount.
MATERIALS = {
    "stone": {"modes": [(410, 0.055, 0.5), (905, 0.050, 0.8), (1480, 0.040, 0.7), (2310, 0.032, 0.6), (3650, 0.022, 0.45), (5200, 0.016, 0.3)], "click": (900, 7000, 0.55), "thud": (92, 0.75)},
    "wood": {"modes": [(196, 0.16, 0.8), (342, 0.13, 1.0), (571, 0.10, 0.75), (893, 0.075, 0.5), (1390, 0.05, 0.35), (2100, 0.03, 0.2)], "click": (500, 3500, 0.30), "thud": (88, 0.45)},
    "metal": {"modes": [(287, 0.9, 0.35), (611, 1.5, 0.6), (1043, 1.3, 0.7), (1622, 1.0, 0.55), (2391, 0.8, 0.5), (3178, 0.55, 0.4), (4466, 0.4, 0.3), (6120, 0.25, 0.2)], "click": (2000, 9000, 0.35), "thud": (105, 0.45)},
    "clay": {"modes": [(520, 0.16, 0.8), (1175, 0.13, 0.9), (1990, 0.09, 0.6), (2860, 0.07, 0.45), (4100, 0.045, 0.3)], "click": (1200, 7000, 0.35), "thud": (110, 0.45)},
}
SOFT, HARD = 0.0030, 0.0004


def knock(rng, material, hard):
    m = MATERIALS[material]
    seconds = max(0.35, 1.05 * max(ring for _, ring, _ in m["modes"]))
    modes = [(hz * rng.uniform(0.96, 1.04), ring * rng.uniform(0.85, 1.1), amount * rng.uniform(0.55, 1.1)) for hz, ring, amount in m["modes"]]
    out = 0.8 * struck(seconds, modes, HARD if hard else SOFT)
    lo, hi, amount = m["click"]
    click = band(noise(rng, 0.05), lo, hi if hard else hi * 0.45) * rise_fall(0.05, 0.0008, 0.016 if hard else 0.024)
    add(out, click, 0, amount * (1.0 if hard else 0.6))
    out += (1.0 if hard else 0.55) * m["thud"][1] * weight(rng, seconds, m["thud"][0], 0.06)
    if hard and material != "metal":  # chips and dust after a hard one
        out += 0.22 * grains(rng, seconds, 500 * rise_fall(seconds, 0.02, 0.18), 1500, 7000)
    # a loose thing touches down again, quieter and sooner each time
    at = rng.uniform(0.07, 0.11)
    for gain in (0.28, 0.12) if hard else (0.16,):
        add(out, struck(0.3, modes, SOFT), at, gain)
        at += rng.uniform(0.035, 0.06)
    return out * edge(len(out), 0.0008, 0.06)


def cloth_drop(rng, hard):
    out = np.zeros(samples(0.5))
    add(out, weight(rng, 0.3, 74, 0.08), 0, 0.9)
    add(out, low(noise(rng, 0.3), 600) * rise_fall(0.3, 0.005, 0.09), 0, 0.5)
    add(out, cloth(rng, 0.45, 4 if hard else 2), 0, 0.4)
    return out * edge(len(out), 0.001, 0.06)


def rolling(rng, material):
    """A loop: the uneven round side of the thing touches the ground again and again, over a low rumble."""
    m = MATERIALS[material]
    seconds = 3.0
    out = np.zeros(samples(seconds))
    turn = 0.5 + 0.5 * np.sin(2 * np.pi * 2.0 * times(seconds))
    at = 0.0
    while at < seconds:
        modes = [(hz * rng.uniform(0.93, 1.07), ring * 0.7, amount * rng.random()) for hz, ring, amount in m["modes"]]
        add_round(out, struck(0.25, modes, rng.uniform(0.0015, 0.004)), at, 0.5 * rng.random() ** 1.5 * (0.4 + turn[min(samples(at), len(turn) - 1)]))
        at += rng.exponential(0.028)
    rumble = np.fft.irfft(np.fft.rfft(noise(rng, seconds)) * np.exp(-0.5 * (np.log2(np.maximum(np.fft.rfftfreq(samples(seconds), 1 / 44100), 1) / 120) / 0.8) ** 2), samples(seconds))
    out += 1.1 * out.std() * rumble / rumble.std() * (0.5 + 0.5 * turn) * slow(rng, seconds, 9, 0.5, 1.0)
    return out


def wade(rng):
    """A foot that goes into shallow water and out again."""
    out = np.zeros(samples(0.5))
    add(out, 0.8 * band(noise(rng, 0.45), 350, 4800) * rise_fall(0.45, 0.018, 0.16) * slow(rng, 0.45, 40, 0.3, 1.0), 0)
    for _ in range(12):
        t = times(0.05)
        hz = rng.uniform(380, 1500)
        add(out, np.sin(2 * np.pi * (hz * t + hz * 3.0 * t * t)) * np.exp(-t / 0.010), 0.03 + 0.3 * rng.random() ** 1.4, 0.30 * rng.random())
    add(out, weight(rng, 0.3, 84, 0.05), 0, 0.35)
    return out * edge(len(out), 0.002, 0.08)


def dig(rng, fill):
    """Earth that is torn loose and falls, or falls and is patted down."""
    seconds = 0.75
    pull = np.zeros(samples(seconds))
    add(pull, rise_fall(0.4, 0.05, 0.16), 0.0 if not fill else 0.04)
    add(pull, rise_fall(0.4, 0.03, 0.22), 0.24 if not fill else 0.12, 0.55)
    out = 0.8 * band(noise(rng, seconds), 260, 2100) * pull * slow(rng, seconds, 50, 0.3, 1.0) + 0.5 * grains(rng, seconds, 700 * pull, 450, 3800)
    add(out, weight(rng, 0.3, 78 if not fill else 66, 0.08), 0.02 if not fill else 0.27, 0.6 if not fill else 0.95)
    return out * edge(len(out), 0.003, 0.08)


def make(put):
    for i in range(5): put.effect(f"step_water_{i + 1}", wade)
    for i in range(3):
        put.effect(f"dig_{i + 1}", lambda rng: dig(rng, False))
        put.effect(f"fill_{i + 1}", lambda rng: dig(rng, True))
    for hard in (False, True):
        size = "hard" if hard else "soft"
        for material in MATERIALS:
            for i in range(3): put.effect(f"hit_{material}_{size}_{i + 1}", lambda rng, m=material, h=hard: knock(rng, m, h))
        for i in range(2): put.effect(f"hit_cloth_{size}_{i + 1}", lambda rng, h=hard: cloth_drop(rng, h))
    for material in ("stone", "wood", "metal", "clay"): put.short_loop(f"roll_{material}", lambda rng, m=material: rolling(rng, m))
