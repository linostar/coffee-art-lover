"""The sounds of the things in the shop: one generator for each effect and each loop.

EFFECTS play once. LOOPS follow a live value: game/scripts/ui/sound.gd moves their volume and pitch.
The number beside a generator is its loudness (LUFS of the loudest 0.4 s): these numbers are the mix.
"""
import math
import random

from synth import (band, bubble, drift, fade, high, low, modes, moving_low, noise, peak, place, room, shape,
                   silence, times, water)

RATE = 24000
# No sound is above this, so that a few of them fit together with the music.
PEAK = 0.5

# Notes of the F major chord: the same key as the music.
F4, G4, A4, C5, D5, F5, A5, C6 = 349.23, 392.0, 440.0, 523.25, 587.33, 698.46, 880.0, 1046.5


def n_of(seconds):
    return int(seconds * RATE)


def puff(rng, seconds, hz, q, points):
    """Air or paper: noise around `hz`, with a loudness along `points`."""
    return shape(band(noise(n_of(seconds), rng), hz, RATE, q), points)


def tap(rng, hz, seconds=0.02):
    """The dull first moment when two things touch."""
    return shape(low(noise(n_of(seconds), rng), hz, RATE), [(0, 0), (0.08, 1), (0.3, 0.3), (1, 0)])


def at(buf, samples, seconds, gain=1.0):
    return place(buf, samples, n_of(seconds), gain)


def keys(hz, seconds=1.0, decay=4.5):
    """A soft key of the electric piano, as in the music."""
    return modes([(hz, 1.0, decay), (hz * 2, 0.22, decay * 1.7), (hz * 3, 0.05, decay * 2.6)], seconds, RATE, 0.006)


# --- Effects ---

def button(rng):
    """A finger on a small piece of wood."""
    return at(modes([(310, 1.0, 75), (655, 0.4, 95), (1130, 0.12, 130)], 0.09, RATE), tap(rng, 1800, 0.012), 0, 0.35)


def card(rng):
    """A paper card slides over the table and stops."""
    buf = puff(rng, 0.17, 2300, 0.6, [(0, 0), (0.25, 0.7), (0.5, 0.35), (0.68, 1), (1, 0)])
    return at(buf, modes([(240, 0.5, 90), (520, 0.2, 110)], 0.07, RATE), 0.11, 0.55)


def page(rng):
    """A heavy page of the book: it lifts, turns in the air and lies down."""
    buf = puff(rng, 0.42, 1500, 0.5, [(0, 0), (0.15, 0.6), (0.4, 0.25), (0.7, 1), (0.8, 0.3), (1, 0)])
    buf = times(buf, drift(len(buf), RATE, rng, 45, 0.45, False))
    return at(buf, tap(rng, 700, 0.05), 0.3, 0.5)


def beans(rng, count, seconds, gain_from, gain_to):
    """Beans on the metal of the basket, and then on other beans."""
    buf = silence(seconds + 0.12, RATE)
    for i in range(count):
        part = i / count
        when = seconds * part ** 0.85 + rng.uniform(0, 0.02)
        size = rng.uniform(0.4, 1.0) * (gain_from + (gain_to - gain_from) * part)
        hz = rng.uniform(850, 1900)
        hit = modes([(hz, 0.8, 210), (hz * 2.3, 0.3 * (1 - part), 260), (rng.uniform(330, 480), 0.5, 120)], 0.04, RATE)
        at(buf, at(hit, tap(rng, 3000, 0.008), 0, 0.6), when, size)
    return buf


def beans_drop(rng):
    return beans(rng, 34, 0.55, 1.0, 0.35)


def beans_back(rng):
    """A scoop takes some beans out."""
    buf = puff(rng, 0.3, 1200, 0.8, [(0, 0), (0.5, 0.5), (1, 0)])
    return at(buf, beans(rng, 14, 0.25, 0.3, 0.8), 0.03, 0.8)


def scale(rng):
    """The scale rests: a small, dull tick and a quiet tone."""
    buf = keys(D5, 0.35, 13)
    return at(buf, tap(rng, 1200, 0.015), 0, 0.3)


def dial(rng):
    """One step of the wooden dial of the grinder."""
    buf = modes([(205, 0.8, 110), (870, 0.7, 170), (1540, 0.35, 230), (2450, 0.08, 300)], 0.06, RATE)
    return at(buf, tap(rng, 2600, 0.008), 0, 0.5)


def clump(rng):
    """A clump of coffee falls apart: a few crumbs, all soft."""
    buf = silence(0.16, RATE)
    for i in range(9):
        at(buf, tap(rng, rng.uniform(700, 1900), rng.uniform(0.01, 0.025)), 0.1 * (i / 9) ** 1.4 + rng.uniform(0, 0.01), 1.0 - 0.08 * i)
    return at(buf, modes([(165, 0.5, 60)], 0.1, RATE, 0.004), 0, 0.5)


def tamper(rng):
    """The steel tamper on the soft bed."""
    buf = modes([(98, 1.0, 34), (196, 0.35, 48), (1240, 0.05, 45), (2010, 0.02, 60)], 0.2, RATE, 0.004)
    return at(buf, tap(rng, 650, 0.07), 0, 0.9)


def shot_start(rng):
    """The switch of the machine, and the pump that wakes up."""
    buf = at(modes([(420, 0.8, 85), (1180, 0.35, 120)], 0.08, RATE), tap(rng, 2200, 0.01), 0, 0.5)
    hum = shape(low([a + 0.5 * b for a, b in zip(modes([(100, 1, 1), (200, 0.5, 1), (300, 0.2, 1)], 0.5, RATE, 0.1), noise(n_of(0.5), rng))], 420, RATE),
                [(0, 0), (0.35, 1), (0.6, 0.7), (1, 0)])
    return at(buf, hum, 0.05, 0.5)


def shot_stop(rng):
    """The switch, and the machine lets its pressure go: a short sigh."""
    buf = at(modes([(370, 0.8, 85), (1020, 0.3, 120)], 0.08, RATE), tap(rng, 2000, 0.01), 0, 0.5)
    sigh = shape(moving_low(noise(n_of(0.5), rng), [(0, 2600), (0.4, 1100), (1, 350)], RATE), [(0, 0), (0.08, 1), (0.4, 0.45), (1, 0)])
    return at(buf, high(sigh, 250, RATE), 0.06, 0.55)


def steam_stop(rng):
    """The last steam leaves the wand."""
    air = moving_low(noise(n_of(0.34), rng), [(0, 3600), (0.5, 1200), (1, 400)], RATE)
    buf = shape(high(air, 300, RATE), [(0, 0), (0.05, 1), (0.35, 0.35), (1, 0)])
    return at(buf, modes([(290, 0.6, 80), (760, 0.25, 110)], 0.08, RATE), 0.02, 0.3)


def smell(rng):
    """Beans move in the bowl, and a slow breath through the nose."""
    breath = puff(rng, 0.85, 900, 0.9, [(0, 0), (0.55, 1), (0.8, 0.5), (1, 0)])
    return at(breath, beans(rng, 10, 0.4, 0.5, 0.2), 0.0, 0.35)


def pen(rng):
    """The tip of the pen touches the cup and draws a short line."""
    buf = puff(rng, 0.14, 1700, 1.2, [(0, 0), (0.1, 0.5), (0.5, 0.25), (1, 0)])
    return at(buf, modes([(1480, 0.5, 120), (2350, 0.15, 150)], 0.05, RATE), 0, 0.4)


def drops(rng):
    """The last three drops after a pour."""
    buf = silence(0.42, RATE)
    for when, hz, gain in ((0.02, 640, 1.0), (0.15, 830, 0.7), (0.31, 720, 0.45)):
        at(buf, bubble(hz, 1.0, RATE, 0.14), when, gain)
    return buf


def water_high(rng):
    """The cone is almost full: a low, round gurgle."""
    buf = silence(0.42, RATE)
    for when, hz in ((0.0, 270), (0.1, 330), (0.19, 300), (0.28, 390)):
        at(buf, bubble(hz, 1.0, RATE, 0.2), when, rng.uniform(0.7, 1.0))
    return buf


def ice(rng):
    """A piece of ice touches the glass, and settles."""
    buf = silence(0.34, RATE)
    for when, gain, up in ((0.0, 1.0, 1.0), (0.055, 0.45, 1.13), (0.1, 0.2, 0.94)):
        glass = modes([(1610 * up, 0.8, 26), (2740 * up, 0.45, 38), (4150 * up, 0.14, 60), (690 * up, 0.4, 90)], 0.22, RATE)
        at(buf, at(glass, tap(rng, 3000, 0.008), 0, 0.4), when, gain)
    return low(buf, 5200, RATE)


def jug(rng):
    """A jug leaves the shelf: steel on wood, and it swings a little."""
    buf = modes([(610, 0.8, 24), (1370, 0.35, 32), (2280, 0.1, 45), (190, 0.7, 60)], 0.26, RATE, 0.002)
    return at(buf, puff(rng, 0.09, 1300, 0.8, [(0, 0), (0.4, 1), (1, 0)]), 0, 0.5)


def glass_empty(rng):
    """The glass goes out in the sink: glugs that get slower and lower, and water."""
    buf = shape(low(noise(n_of(0.85), rng), 900, RATE), [(0, 0), (0.15, 0.3), (0.6, 0.22), (1, 0)])
    when = 0.02
    for i in range(6):
        at(buf, bubble(430 - 38 * i, 1.0, RATE, 0.25), when, 1.0 - 0.09 * i)
        when += 0.085 + 0.012 * i
    return buf


def good(rng):
    """A step went well: two soft keys, up to the home note."""
    return at(keys(C5, 1.0), keys(F5, 0.9), 0.11, 0.9)


def not_yet(rng):
    """Friendly, not wrong: two lower keys, a small step down that stays open."""
    return at(keys(A4, 0.9, 5.5), keys(G4, 0.75, 5.5), 0.15, 0.85)


def star(low_note, high_note):
    """A star: a soft key with a low one under it. Each star stands on the last one."""
    return lambda rng: at(keys(low_note, 1.3, 3.2), keys(high_note, 1.2, 3.6), 0.015, 0.9)


def door_bell(rng):
    """The small brass bell over the door swings two times. Far away, and not bright."""
    buf = silence(1.35, RATE)
    for when, gain in ((0.0, 1.0), (0.19, 0.55), (0.43, 0.22)):
        at(buf, modes([(C6, 1.0, 4.6), (C6 * 2.01, 0.28, 8.0), (C6 * 2.74, 0.12, 13.0), (C6 * 0.5, 0.15, 6.0)], 0.9, RATE, 0.003), when, gain)
    return low(buf, 3800, RATE)


def cup_down(rng):
    """A cup comes to rest on its saucer."""
    buf = silence(0.3, RATE)
    for when, gain, up in ((0.0, 1.0, 1.0), (0.048, 0.42, 1.04), (0.081, 0.18, 1.02)):
        hit = modes([(1180 * up, 0.8, 44), (1990 * up, 0.45, 58), (3080 * up, 0.13, 80), (320, 0.7, 70)], 0.2, RATE)
        at(buf, at(hit, tap(rng, 2400, 0.008), 0, 0.4), when, gain)
    return low(buf, 5000, RATE)


def sip(rng):
    """A small, careful sip of something hot."""
    air = band(noise(n_of(0.36), rng), 1500, RATE, 1.4)
    buf = times(shape(air, [(0, 0), (0.2, 0.35), (0.75, 1), (0.86, 0.2), (1, 0)]), drift(n_of(0.36), RATE, rng, 60, 0.6, False))
    return at(buf, bubble(340, 1.0, RATE, 0.2), 0.36, 0.08)


# --- Loops: the length is a whole number of the turns that they have. ---

def grinder(rng):
    """The motor (50 Hz and its family) and the beans between the burrs."""
    n = n_of(2.0)
    motor = [0.0] * n
    for hz, amp in ((100, 0.8), (150, 0.35), (200, 0.5), (300, 0.22), (450, 0.1)):
        motor = [m + s for m, s in zip(motor, steady(hz, amp, n))]
    grit = band(noise(n, rng), 950, RATE, 0.7, True)
    grit = times(grit, drift(n, RATE, rng, 60, 0.55))
    crack = [0.0] * n
    for _ in range(70):
        place(crack, tap(rng, rng.uniform(900, 2400), 0.015), rng.randrange(n), rng.uniform(0.2, 1.0), True)
    return low([0.35 * a + 0.9 * b + 0.45 * c for a, b, c in zip(motor, grit, crack)], 3400, RATE, loop=True)


def steady(hz, amp, n):
    """A tone that fits a whole number of times in the loop."""
    w = 2.0 * math.pi * round(hz * n / RATE) / n
    return [amp * math.sin(w * i) for i in range(n)]


def comb(rng):
    """Thin needles through ground coffee: dry, soft and grainy."""
    n = n_of(2.4)
    soft = times(band(noise(n, rng), 1500, RATE, 0.6, True), drift(n, RATE, rng, 24, 0.4))
    grains = [0.0] * n
    for _ in range(170):
        place(grains, tap(rng, rng.uniform(1000, 3200), 0.006), rng.randrange(n), rng.uniform(0.1, 0.7), True)
    return low([0.8 * a + 0.5 * b for a, b in zip(soft, grains)], 3800, RATE, loop=True)


def press(rng):
    """Coffee under the tamper: it creaks a little and gets dense."""
    n = n_of(2.0)
    body = times(low(noise(n, rng), 420, RATE, loop=True), drift(n, RATE, rng, 12, 0.5))
    grains = [0.0] * n
    for _ in range(110):
        place(grains, tap(rng, rng.uniform(350, 1300), 0.018), rng.randrange(n), rng.uniform(0.1, 0.8), True)
    return [0.8 * a + 0.55 * b for a, b in zip(body, grains)]


def pump(rng):
    """The pump of the espresso machine, behind its steel."""
    n = n_of(2.0)
    buf = low(noise(n, rng), 260, RATE, loop=True)
    buf = [0.5 * s for s in buf]
    for hz, amp in ((50, 0.25), (100, 0.6), (200, 0.3), (300, 0.12), (400, 0.05)):
        buf = [a + b for a, b in zip(buf, steady(hz, amp, n))]
    return times(buf, drift(n, RATE, rng, 3, 0.12))


def stream_thin(rng):
    """Single drops in the glass. There is time between them."""
    n = n_of(4.0)
    buf = [0.0] * n
    for i in range(26):
        hz = rng.uniform(620, 1050)
        when = int((i + rng.uniform(-0.3, 0.3)) * n / 26)
        place(buf, bubble(hz, 1.0, RATE, rng.uniform(0.08, 0.16)), when, rng.uniform(0.45, 1.0), True)
        place(buf, tap(rng, 2200, 0.008), when, 0.12, True)
    return buf


def stream_even(rng):
    """A thin, calm stream: many small bubbles, close together."""
    n = n_of(3.0)
    buf = water(n, RATE, rng, 150, 520, 1900)
    air = band(noise(n, rng), 1500, RATE, 0.6, True)
    return [a + 0.10 * b for a, b in zip(low(buf, 3600, RATE, loop=True), air)]


def stream_gush(rng):
    """Too fast: a wide stream that splashes, with low, large bubbles."""
    n = n_of(3.0)
    deep = water(n, RATE, rng, 90, 240, 900)
    splash = times(band(noise(n, rng), 1100, RATE, 0.5, True), drift(n, RATE, rng, 9, 0.45))
    return low([a + 0.55 * b for a, b in zip(deep, splash)], 3400, RATE, loop=True)


def steam_open(rng):
    """Steam in the air, beside the milk: thin and empty."""
    n = n_of(2.6)
    air = high(low(noise(n, rng), 6500, RATE, loop=True), 2200, RATE, loop=True)
    return times(air, drift(n, RATE, rng, 6, 0.12))


def steam_hiss(rng):
    """Air goes in: broad, soft and even, like paper that tears slowly."""
    n = n_of(3.0)
    air = low(high(noise(n, rng), 500, RATE, 0.6, True), 3300, RATE, 0.6, True)
    fine = water(n, RATE, rng, 120, 900, 2400)
    return times([a + 0.35 * b for a, b in zip(air, fine)], drift(n, RATE, rng, 9, 0.14))


def steam_splutter(rng):
    """Big bubbles at the surface: it spits and stops, with no rhythm."""
    n = n_of(3.4)
    buf, when = [0.0] * n, 0.0
    while when < n - 400:
        gain = rng.uniform(0.25, 1.0)
        length = rng.uniform(0.02, 0.085)
        spit = shape(low(noise(n_of(length), rng), rng.uniform(900, 2800), RATE), [(0, 0), (0.12, 1), (0.5, 0.5), (1, 0)])
        place(buf, spit, int(when), 0.8 * gain, True)
        place(buf, bubble(rng.uniform(170, 520), 1.0, RATE, 0.25), int(when) + 60, 0.9 * gain, True)
        when += n_of(length * 0.6 + rng.expovariate(16))
    # The steam itself never stops.
    air = band(noise(n, rng), 2000, RATE, 0.5, True)
    return [a + 0.1 * b for a, b in zip(buf, air)]


def steam_roll(rng):
    """The milk turns: deep, round and calm. The turn is a slow wave in the loudness."""
    n = n_of(3.0)
    deep = low(noise(n, rng), 330, RATE, 0.9, True)
    hollow = band(noise(n, rng), 235, RATE, 5.0, True)
    air = band(noise(n, rng), 1300, RATE, 0.5, True)
    out = []
    for i in range(n):
        turn = 1.0 + 0.24 * math.sin(2 * math.pi * 12 * i / n) + 0.08 * math.sin(2 * math.pi * 24 * i / n)
        out.append(turn * (deep[i] + 1.4 * hollow[i]) + 0.035 * air[i])
    return out


def steam_screech(rng):
    """The wand sings against the milk. It is a clear tone, but a low and breathy one, so it does not hurt."""
    n = n_of(3.0)
    # 1.05 to 1.6 kHz: under the range where the ear is most sensitive.
    sing = [0.0] * n
    for hz, q, gain in ((1050, 26, 1.0), (1585, 30, 0.6), (2110, 30, 0.14)):
        sing = [a + gain * b for a, b in zip(sing, band(band(noise(n, rng), hz, RATE, q, True), hz, RATE, q / 3, True))]
    shake = [1.0 + 0.3 * math.sin(2 * math.pi * 57 * i / n) for i in range(n)]
    air = low(high(noise(n, rng), 400, RATE, loop=True), 1800, RATE, loop=True)
    top = peak(sing)
    return [0.75 * a * s / top + 0.10 * b for a, s, b in zip(sing, shake, air)]


def milk_pour(rng):
    """Milk in coffee from close above: thick and round, almost without splashes."""
    n = n_of(3.0)
    buf = water(n, RATE, rng, 55, 230, 780, 1.4)
    body = times(low(noise(n, rng), 520, RATE, loop=True), drift(n, RATE, rng, 6, 0.3))
    return low([a + 0.35 * b for a, b in zip(buf, body)], 1700, RATE, loop=True)


def water_pour(rng):
    """The thin stream of the kettle on wet coffee."""
    n = n_of(3.0)
    buf = water(n, RATE, rng, 110, 420, 1500)
    patter = times(low(high(noise(n, rng), 300, RATE, loop=True), 1500, RATE, loop=True), drift(n, RATE, rng, 14, 0.25))
    return [a + 0.4 * b for a, b in zip(buf, patter)]


def drip(rng):
    """Coffee drips from the cone in the server below: hollow, with the glass around it."""
    n = n_of(4.4)
    buf = [0.0] * n
    for i in range(24):
        when = int((i + rng.uniform(-0.28, 0.28)) * n / 24)
        place(buf, bubble(rng.choice((560, 640, 700, 790, 910)) * rng.uniform(0.97, 1.03), 1.0, RATE, 0.15), when, rng.uniform(0.4, 1.0), True)
    glass = band(buf, 1240, RATE, 9, True)
    return [a + 0.6 * b for a, b in zip(buf, glass)]


def bloom(rng):
    """Fresh coffee lets its gas go: many very small bubbles that open."""
    n = n_of(3.2)
    buf = water(n, RATE, rng, 60, 900, 2600, 1.3)
    foam = [0.0] * n
    for _ in range(240):
        place(foam, tap(rng, rng.uniform(1200, 3000), 0.004), rng.randrange(n), rng.uniform(0.05, 0.6), True)
    return low([a + 0.4 * b for a, b in zip(buf, foam)], 4200, RATE, loop=True)


def glass_fill(rng):
    """A drink that runs in a glass. The game makes it higher when the glass gets full."""
    n = n_of(3.0)
    buf = water(n, RATE, rng, 95, 380, 1300)
    hollow = band(noise(n, rng), 620, RATE, 3.0, True)
    return low([a + 0.35 * b for a, b in zip(buf, hollow)], 3000, RATE, loop=True)


# name: (generator, loudness, part of the room). The room is only a little: the things are close.
EFFECTS = {
    "button": (button, -28, 0.12),
    "card": (card, -27, 0.12),
    "page": (page, -25, 0.12),
    "beans_drop": (beans_drop, -22, 0.15),
    "beans_back": (beans_back, -25, 0.15),
    "scale": (scale, -28, 0.15),
    "dial": (dial, -30, 0.12),
    "clump": (clump, -25.5, 0.1),
    "tamper": (tamper, -24, 0.12),
    "shot_start": (shot_start, -23, 0.15),
    "shot_stop": (shot_stop, -23, 0.18),
    "steam_stop": (steam_stop, -26, 0.18),
    "smell": (smell, -27, 0.1),
    "pen": (pen, -28, 0.12),
    "drops": (drops, -26, 0.2),
    "water_high": (water_high, -24, 0.15),
    "ice": (ice, -23, 0.2),
    "jug": (jug, -25, 0.18),
    "glass_empty": (glass_empty, -23, 0.18),
    "good": (good, -20, 0.35),
    "not_yet": (not_yet, -21.5, 0.35),
    "star_1": (star(F4, C5), -20, 0.4),
    "star_2": (star(A4, F5), -19.5, 0.4),
    "star_3": (star(C5, A5), -19, 0.4),
    "door_bell": (door_bell, -24, 0.5),
    "cup_down": (cup_down, -26, 0.2),
    "sip": (sip, -27, 0.12),
}
LOOPS = {
    "grinder": (grinder, -21),
    "comb": (comb, -27),
    "press": (press, -26),
    "pump": (pump, -28),
    "stream_thin": (stream_thin, -25),
    "stream_even": (stream_even, -25),
    "stream_gush": (stream_gush, -22),
    "steam_open": (steam_open, -28),
    "steam_hiss": (steam_hiss, -23),
    "steam_splutter": (steam_splutter, -22),
    "steam_roll": (steam_roll, -22),
    "steam_screech": (steam_screech, -25),
    "milk_pour": (milk_pour, -24),
    "water_pour": (water_pour, -24),
    "drip": (drip, -27),
    "bloom": (bloom, -29),
    "glass_fill": (glass_fill, -23),
}


def render(name):
    """The samples of an effect or a loop before the loudness is set. Each has its own seed."""
    rng = random.Random("coffee/" + name)
    if name in LOOPS:
        samples = LOOPS[name][0](rng)
        middle = sum(samples) / len(samples)
        return [s - middle for s in high([s - middle for s in samples], 45, RATE, loop=True)]
    generate, _, wet = EFFECTS[name]
    dry = generate(rng)
    dry += silence(0.18, RATE)
    heard = [a + wet * b for a, b in zip(dry, room(dry, RATE, 0.28))]
    return fade(high(heard, 45, RATE), RATE, 0.0005, 0.06)
