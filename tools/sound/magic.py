"""Magic, built from what it does: air that heats, pressure that leaves, mana that gathers. No sound here belongs to one spell only.
The lengths of the beginnings are those of the pictures (game/look/fx/heat_fx.gd LANDS, push_fx.gd SQUEEZE)."""
import numpy as np

from dsp import add, add_round, band, coloured, edge, grains, high, in_room, low, noise, rise_fall, room, samples, slow, soften, swept, times

HEAT_LANDS = 0.23
SQUEEZE = 0.045
# The one family of pitches of mana: A, with pure fifths, fourths and thirds.
A = 220.0


def tone(hz, seconds, shape, partials=((1, 1.0), (2, 0.22), (3, 0.08)), drift=0.0):
    t = times(seconds)
    wobble = 1 + drift * np.sin(2 * np.pi * 0.31 * t + hz)
    return sum(a * np.sin(2 * np.pi * np.cumsum(hz * k * wobble) / 44100) for k, a in partials) * shape


def heat_gather(rng):
    """Quiet: air is drawn in and warms, up to the moment the heat lands."""
    seconds = HEAT_LANDS + 0.14
    t = times(seconds)
    up = np.where(t < HEAT_LANDS, (t / HEAT_LANDS) ** 2.2, np.exp(-(t - HEAT_LANDS) / 0.035))
    x = 0.8 * swept(noise(rng, seconds), 420 * 5 ** np.clip(t / HEAT_LANDS, 0, 1), 1.1)
    x += 0.10 * tone(A * 2, seconds, np.ones(len(t)), ((1, 1.0), (1.5, 0.5), (2.01, 0.3)))
    return x * up * edge(len(t), 0.01, 0.05)


def heat_burst(rng, size):
    """Fire that catches: a soft low thump of air, a breath of flame that opens and closes, sparks after it."""
    seconds = 0.9 + 0.9 * size
    t = times(seconds)
    centre = 260 + (1500 + 900 * size) * np.exp(-t / (0.07 + 0.08 * size))
    flame = swept(coloured(rng, seconds, 2.0), centre, 2.2) * rise_fall(seconds, 0.018, 0.30 + 0.45 * size, 3.2) * slow(rng, seconds, 24, 0.45, 1.0)
    thump = np.sin(2 * np.pi * np.cumsum(46 + 62 * np.exp(-t / 0.05)) / 44100) * rise_fall(seconds, 0.006, 0.16 + 0.22 * size)
    sparks = grains(rng, seconds, (40 + 90 * size) * np.exp(-t / (0.25 + 0.35 * size)), 1800, 8500, (0.0006, 0.003), 2.2)
    out = 1.5 * flame + (0.35 + 0.75 * size) * thump + 0.55 * sparks
    return soften(out * edge(len(t), 0.001, 0.12), 0.9)


def fire(rng, seconds, big):
    """A loop: slow tongues of flame, the crackle of what burns, now and then a snap."""
    n = samples(seconds + 1.0)
    tongues = slow(rng, seconds + 1, 6, 0.25, 1.0) * slow(rng, seconds + 1, 1.1, 0.5, 1.0)
    x = 1.0 * band(coloured(rng, seconds + 1, 4.5), 55 if big else 110, 520 if big else 750) * tongues
    x += 0.10 * band(noise(rng, seconds + 1), 1500, 7000) * slow(rng, seconds + 1, 3, 0.2, 1.0)
    bursts = slow(rng, seconds + 1, 2.2) ** 4
    x += 0.75 * grains(rng, seconds + 1, (10 + 120 * bursts) * (1.0 if big else 0.7), 900, 7500, (0.0005, 0.003), 2.4)
    for _ in range(int(seconds * (0.9 if big else 0.45))):
        snap = band(noise(rng, 0.06), 600, 5000) * rise_fall(0.06, 0.0006, 0.018)
        add(x, snap, rng.uniform(0, seconds + 0.9), rng.uniform(0.6, 1.7))
    return x[:n]


def steam(rng):
    seconds = 2.2
    t = times(seconds)
    x = swept(noise(rng, seconds), 5200 - 1500 * t / seconds, 1.5) * rise_fall(seconds, 0.09, 1.3, 3.0) * slow(rng, seconds, 14, 0.55, 1.0)
    return high(x, 1200) + 0.12 * grains(rng, seconds, 160 * np.exp(-t / 0.5), 900, 3000)


def push(rng):
    """Squeezed air that leaves: a short breath in, then a front that is felt more than heard and runs away from the caster."""
    seconds = 1.5
    t = times(seconds)
    s = np.maximum(t - SQUEEZE, 0)
    inward = swept(noise(rng, seconds), 900 + 14000 * np.clip(t / SQUEEZE, 0, 1), 1.0) * np.clip(t / SQUEEZE, 0, 1) ** 2 * (t < SQUEEZE + 0.004)
    front = swept(coloured(rng, seconds, 2.5), 130 + 1150 * np.exp(-s / 0.085), 1.9) * rise_fall(seconds, 0.006, 0.42, 3.0)
    wake = swept(noise(rng, seconds), 420 + 500 * np.exp(-s / 0.3), 1.3) * rise_fall(seconds, 0.12, 0.6, 3.5) * slow(rng, seconds, 18, 0.4, 1.0)
    out = 0.28 * inward
    add(out, 1.8 * front + 0.5 * wake, SQUEEZE)
    return soften(low(out, 6500) * edge(len(t), 0.004, 0.2), 0.8)


def push_weight(rng):
    """Only the low part: two falling waves close together, with overtones that small speakers can still give."""
    seconds = 1.3
    t = times(seconds)
    phase = 2 * np.pi * np.cumsum(38 + 58 * np.exp(-t / 0.07)) / 44100
    x = (np.sin(phase) + 0.30 * np.sin(2 * phase + 0.4) + 0.12 * np.sin(3 * phase)) * rise_fall(seconds, 0.008, 0.55, 4.0)
    x += 0.35 * low(coloured(rng, seconds, 5), 130) * rise_fall(seconds, 0.05, 0.9, 4.0)
    out = np.zeros(samples(SQUEEZE + seconds))
    add(out, x, SQUEEZE)
    return soften(out * edge(len(out), 0.002, 0.2), 1.3)


def refused(rng):
    """Something closes softly: air that starts and is stopped, and two dull knocks. No alarm."""
    seconds = 0.5
    out = np.zeros(samples(seconds))
    t = times(0.16)
    add(out, swept(noise(rng, 0.16), 900 * 2.2 ** (t / 0.16), 1.2) * (t / 0.16) ** 1.5 * edge(len(t), 0.005, 0.012), 0, 0.5)
    for at, hz, gain in ((0.15, 156, 1.0), (0.235, 131, 0.6)):
        t = times(0.22)
        add(out, np.sin(2 * np.pi * hz * t) * rise_fall(0.22, 0.006, 0.10) + 0.25 * low(noise(rng, 0.22), 700) * rise_fall(0.22, 0.003, 0.03), at, gain)
    return low(out, 2200)


def glass(rng, hz, seconds, shape=None):
    """A small clear voice of mana, soft at the start."""
    shape = rise_fall(seconds, 0.035, seconds * 0.75) if shape is None else shape
    return tone(hz * rng.uniform(0.999, 1.001), seconds, shape, ((1, 1.0), (2.0, 0.16), (2.76, 0.07), (5.4, 0.02)))


def mana_flow(rng, seconds=10.0):
    """A loop while mana comes in: small high voices that come and go over a breath of air. Quiet by nature."""
    left, right = np.zeros(samples(seconds)), np.zeros(samples(seconds))
    for i in range(34):
        hz = A * rng.choice([2, 2.25, 3, 3.375, 4, 4.5, 6])
        voice = glass(rng, hz, 1.6) * rng.uniform(0.25, 1.0) * (3 * A / hz) ** 0.7
        pan = rng.uniform(0.15, 0.85)
        at = seconds * (i + rng.uniform(0, 0.8)) / 34
        add_round(left, voice, at, np.cos(pan * np.pi / 2))
        add_round(right, voice, at, np.sin(pan * np.pi / 2))
    return np.stack([left, right], 1)


def ring_full(rng):
    """The store has grown: one warm chord that opens slowly, low voices first."""
    seconds = 4.5
    out = np.zeros((samples(seconds), 2))
    for i, ratio in enumerate((0.5, 1, 1.5, 2, 2.5, 3, 4)):
        voice = glass(rng, A * ratio, seconds - 0.16 * i, rise_fall(seconds - 0.16 * i, 0.22, 3.0, 4.2)) * 0.8 ** i
        for side in (0, 1): add(out[:, side], voice, 0.16 * i, 0.5 + 0.35 * (1 if (i % 2) == side else -1) * (i > 1))
    return in_room(out, room(rng, 2.4, 4000), 0.5)


def breath(rng, seconds, inward):
    """Air like a slow wave on a shore, with a hint of a tone that rises with the breath in and sinks with the breath out."""
    t = times(seconds) / seconds
    shape = np.sin(np.pi * t ** (1.35 if inward else 0.6)) ** 1.6
    way = t if inward else 1 - t
    x = swept(coloured(rng, seconds, 3), 340 * 2.3 ** way, 1.5) * shape
    hum = tone(A / 2, seconds, shape, ((1, 1.0), (2, 0.35), (3, 0.12 + 0.1 * inward)), 0.002)
    return 1.0 * x + 0.13 * hum


def place(rng, low_voice):
    """The tone of a strong place, a loop. The frozen one is high, thin and beats slowly; the old tree hums low like a hollow trunk.
    Every pitch fits the loop a whole number of times."""
    seconds = 12.0
    t = times(seconds)
    fit = lambda hz: round(hz * seconds) / seconds
    if low_voice:
        rows = [(82.5, 1.0), (82.83, 0.8), (123.75, 0.6), (165, 0.45), (165.5, 0.35), (247.5, 0.22), (330, 0.12), (412.5, 0.06)]
    else:
        rows = [(660, 0.9), (661.2, 0.7), (990, 0.6), (991.4, 0.5), (1485, 0.4), (1980, 0.26), (1983, 0.22), (2970, 0.10)]
    out = np.zeros(len(t))
    for i, (hz, amount) in enumerate(rows):
        swell = 0.6 + 0.4 * np.sin(2 * np.pi * (1 + i % 3) * t / seconds + i * 1.7)
        out += amount * swell * np.sin(2 * np.pi * fit(hz) * t + i)
    return out


def read_open(rng, opening):
    """The world draws back, or returns: a wide breath with a fifth inside it."""
    seconds = 1.5
    t = times(seconds) / seconds
    shape = np.sin(np.pi * t ** (0.45 if opening else 1.5)) ** 2
    x = swept(coloured(rng, seconds, 2), 1500 * (0.16 ** t if opening else 0.16 ** (1 - t)), 1.3) * shape
    x += 0.22 * tone(A, seconds, shape, ((1, 1.0), (1.5, 0.6), (3, 0.12)))
    return in_room(x, room(rng, 1.4, 3000), 0.35)


def read_tone(rng):
    """What is left in the grey world: the thing itself, one still voice. A loop; the game gives it the pitch of the material."""
    seconds = 8.0
    t = times(seconds)
    rows = [(220, 1.0), (220.25, 0.7), (330, 0.4), (440, 0.25), (440.5, 0.2), (660, 0.08)]
    return sum(a * (0.7 + 0.3 * np.sin(2 * np.pi * (1 + i % 2) * t / seconds + i)) * np.sin(2 * np.pi * hz * t + i) for i, (hz, a) in enumerate(rows))


def make(put):
    for i in range(3):
        put.effect(f"heat_gather_{i + 1}", heat_gather)
        put.effect(f"heat_small_{i + 1}", lambda rng: heat_burst(rng, 0.15))
        put.effect(f"heat_large_{i + 1}", lambda rng: heat_burst(rng, 1.0))
        put.effect(f"push_{i + 1}", push)
        put.effect(f"refused_{i + 1}", refused)
    for i in range(2):
        put.effect(f"push_weight_{i + 1}", push_weight)
        put.effect(f"steam_{i + 1}", steam)
    put.bed("fire_small", lambda rng: fire(rng, 9.0, False), 1.0)
    put.bed("fire_camp", lambda rng: fire(rng, 16.0, True), 1.0)
    put.bed("mana_flow", mana_flow)
    put.bed("place_frost", lambda rng: place(rng, False))
    put.bed("place_roots", lambda rng: place(rng, True))
    put.bed("read_tone", read_tone)
    put.long_effect("ring_full", ring_full)
    put.long_effect("breath_in", lambda rng: breath(rng, 4.0, True))
    put.long_effect("breath_out", lambda rng: breath(rng, 6.0, False))
    put.long_effect("read_open", lambda rng: read_open(rng, True))
    put.long_effect("read_close", lambda rng: read_open(rng, False))
