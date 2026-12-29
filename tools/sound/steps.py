"""Footsteps, cloth and landings. A step is a contact in two parts, the heel and then the ball of the foot; what lies on the ground
breaks and rubs under the pressure, what is hard under it answers with a knock."""
import numpy as np

from dsp import add, band, coloured, edge, grains, high, low, noise, rise_fall, samples, slow, struck, times

VARIATIONS = 5
# thud: the weight, Hz and amount. grain: loose things, grains a second, their pitches and amount. rub: friction, its band and amount.
# knock: a hard floor, as modes. ball: when the ball of the foot comes down, seconds. long: how much longer the ground goes on.
# soft: seconds the heel takes to sink in, 0.006 when not given.
GROUNDS = {
    "grass": {"thud": (72, 0.55), "grain": (1500, 2200, 8000, 0.13), "rub": (1100, 6000, 1.15), "knock": [], "ball": 0.085, "long": 1.5, "soft": 0.022},
    "earth": {"thud": (88, 0.95), "grain": (350, 500, 3200, 0.40), "rub": (250, 1800, 0.35), "knock": [(210, 0.05, 0.30)], "ball": 0.075, "long": 1.0},
    "gravel": {"thud": (92, 0.45), "grain": (2300, 1100, 6800, 1.25), "rub": (700, 3500, 0.30), "knock": [], "ball": 0.09, "long": 1.25},
    "stone": {"thud": (120, 0.50), "grain": (260, 1500, 6000, 0.25), "rub": (1200, 5000, 0.14), "knock": [(640, 0.030, 0.55), (1130, 0.022, 0.45), (2150, 0.014, 0.35), (3400, 0.010, 0.25)], "ball": 0.07, "long": 0.8},
    "wood": {"thud": (98, 0.80), "grain": (60, 900, 2600, 0.10), "rub": (500, 2400, 0.10), "knock": [(148, 0.13, 0.95), (236, 0.10, 0.70), (392, 0.075, 0.45), (610, 0.05, 0.30), (980, 0.03, 0.18)], "ball": 0.075, "long": 1.0},
    "sand": {"thud": (68, 0.50), "grain": (4200, 2000, 7500, 0.13), "rub": (800, 4600, 1.3), "knock": [], "ball": 0.095, "long": 1.5, "soft": 0.016},
    "snow": {"thud": (76, 0.55), "grain": (4200, 700, 3600, 0.75), "rub": (500, 2600, 0.55), "knock": [], "ball": 0.105, "long": 1.7, "soft": 0.014},
    "mud": {"thud": (64, 0.80), "grain": (240, 300, 1500, 0.65), "rub": (200, 1300, 0.75), "knock": [], "ball": 0.10, "long": 1.5},
}


def press(seconds, ball, long, soft, rng):
    """How hard the foot rubs and breaks what lies there: a peak for the heel, a softer and longer one for the ball."""
    heel = rise_fall(seconds, soft, 0.055 * long, 3.0)
    rest = np.zeros(samples(seconds))
    add(rest, rise_fall(seconds, 0.022, 0.095 * long, 3.0), ball * rng.uniform(0.85, 1.2), rng.uniform(0.55, 0.85))
    return heel + rest


def weight(rng, seconds, hz, ring=0.07):
    t = times(seconds)
    hz *= rng.uniform(0.92, 1.08)
    phase = 2 * np.pi * np.cumsum(hz * (1 + 0.9 * np.exp(-t / 0.012))) / 44100
    return np.sin(phase) * np.exp(-6.91 * t / (ring * 2.4)) * np.clip(t / 0.003, 0, 1)


def step(rng, ground):
    g = GROUNDS[ground]
    seconds = 0.30 + 0.12 * (g["long"] - 0.8)
    pressure = press(seconds, g["ball"], g["long"], g.get("soft", 0.006), rng)
    out = g["thud"][1] * weight(rng, seconds, g["thud"][0])
    add(out, weight(rng, seconds, g["thud"][0] * 1.15), g["ball"], 0.35 * g["thud"][1])
    count, lo, hi, amount = g["grain"]
    out += amount * grains(rng, seconds, count * pressure, lo, hi)
    rub = band(noise(rng, seconds), *g["rub"][:2]) * pressure * slow(rng, seconds, 45, 0.35, 1.0)
    out += 0.45 * g["rub"][2] * rub
    if g["knock"]:
        modes = [(hz * rng.uniform(0.94, 1.06), ring * rng.uniform(0.85, 1.15), amount * rng.uniform(0.6, 1.1)) for hz, ring, amount in g["knock"]]
        out += 0.8 * struck(seconds, modes, 0.0012)
        add(out, struck(seconds, modes, 0.0022), g["ball"], 0.40)
    if ground == "snow":  # packed snow squeaks a little when it gives way
        t = times(seconds)
        out += 0.10 * np.sin(2 * np.pi * np.cumsum(rng.uniform(620, 820) + 260 * t) / 44100) * pressure * slow(rng, seconds, 70)
    if ground == "mud":  # the foot comes loose again
        t = times(0.06)
        add(out, np.sin(2 * np.pi * (300 * t + 2600 * t * t)) * np.sin(np.pi * t / 0.06) ** 2, seconds - 0.14, 0.18)
    return out * edge(len(out), 0.0015, 0.05)


def cloth(rng, seconds, folds=5):
    """Folds that slide over each other: soft bursts of high noise, one after the other."""
    n = samples(seconds)
    shape = np.zeros(n)
    for i in range(folds):
        add(shape, rise_fall(0.22, rng.uniform(0.02, 0.07), 0.14, 3.0), i / folds * max(seconds - 0.2, 0.01) * rng.uniform(0.7, 1.1), rng.uniform(0.35, 1.0))
    x = band(coloured(rng, seconds, 3), 700, 6500) * slow(rng, seconds, 38, 0.25, 1.0)
    return x * shape * edge(n, 0.01, 0.08) + 0.05 * grains(rng, seconds, 300 * shape, 1500, 5000)


def landing(rng):
    """The weight of a jump that ends; the ground's own step sounds over it."""
    out = weight(rng, 0.45, 58, 0.13) + 0.5 * weight(rng, 0.45, 96, 0.06)
    out += 0.35 * low(noise(rng, 0.45), 420) * rise_fall(0.45, 0.004, 0.10)
    add(out, cloth(rng, 0.35, 3), 0.03, 0.28)
    return out * edge(len(out), 0.001, 0.08)


def sit(rng):
    out = np.zeros(samples(1.25))
    add(out, cloth(rng, 0.8, 6), 0.0, 0.9)
    add(out, weight(rng, 0.3, 70), 0.55, 0.55)
    add(out, cloth(rng, 0.45, 3), 0.68, 0.7)
    return out


def make(put):
    for ground in GROUNDS:
        for i in range(VARIATIONS): put.effect(f"step_{ground}_{i + 1}", lambda rng, g=ground: step(rng, g))
    for i in range(VARIATIONS): put.effect(f"cloth_{i + 1}", lambda rng: high(cloth(rng, 0.42, 4), 400))
    for i in range(3): put.effect(f"land_{i + 1}", landing)
    for i in range(2): put.effect(f"sit_{i + 1}", sit)
