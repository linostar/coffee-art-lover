"""Small synthesis kit for the sounds and the music: standard library only, no clock, fixed seeds.

A sound is a list of floats. Things in the shop are made of three parts: struck things are a few decaying
sines (`modes`), air and paper are filtered noise (`noise`, `band`), and water is many small bubbles
(`bubble`): each one is a short sine that rises, which is how real water sounds.
With `loop=True` a filter runs over the sound two times, so its state at the end fits the start, and
place() wraps around. So a loop has no seam and needs no crossfade.
The room and the loudness measure are the same for all, so that everything stands in one small shop.
"""
import math
import operator

TAU = 2.0 * math.pi


def silence(seconds, rate):
    return [0.0] * int(seconds * rate)


def place(buf, samples, start, gain=1.0, wrap=False):
    """Adds `samples` to `buf` from the index `start`. It grows, or it wraps around to the start."""
    end = start + len(samples)
    if wrap:
        size, pos = len(buf), 0
        at = start % size
        while pos < len(samples):
            count = min(len(samples) - pos, size - at)
            buf[at:at + count] = map(operator.add, buf[at:at + count], [s * gain for s in samples[pos:pos + count]])
            pos, at = pos + count, 0
        return buf
    if len(buf) < end:
        buf.extend([0.0] * (end - len(buf)))
    buf[start:end] = map(operator.add, buf[start:end], [s * gain for s in samples])
    return buf


def curve(points, n):
    """A line through (part 0..1, value) points."""
    out, k = [], 0
    for i in range(n):
        t = i / max(1, n - 1)
        while k < len(points) - 2 and t > points[k + 1][0]:
            k += 1
        (t0, v0), (t1, v1) = points[k], points[k + 1]
        out.append(v0 + (v1 - v0) * min(1.0, max(0.0, (t - t0) / max(1e-9, t1 - t0))))
    return out


def shape(samples, points):
    return [s * e for s, e in zip(samples, curve(points, len(samples)))]


def noise(n, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def _coefficients(kind, hz, q, rate):
    """The well known biquad formulas of R. Bristow-Johnson."""
    w = TAU * min(hz, 0.45 * rate) / rate
    cos, alpha = math.cos(w), math.sin(w) / (2.0 * q)
    if kind == "low":
        b = ((1 - cos) / 2, 1 - cos, (1 - cos) / 2)
    elif kind == "high":
        b = ((1 + cos) / 2, -(1 + cos), (1 + cos) / 2)
    else:
        b = (alpha, 0.0, -alpha)
    a0 = 1 + alpha
    return b[0] / a0, b[1] / a0, b[2] / a0, -2 * cos / a0, (1 - alpha) / a0


def biquad(samples, coefficients, loop=False):
    b0, b1, b2, a1, a2 = coefficients
    s1 = s2 = 0.0
    out = []
    for turn in range(2 if loop else 1):
        out = []
        add = out.append
        for x in samples:
            y = b0 * x + s1
            s1 = b1 * x - a1 * y + s2
            s2 = b2 * x - a2 * y
            add(y)
    return out


def low(samples, hz, rate, q=0.707, loop=False):
    return biquad(samples, _coefficients("low", hz, q, rate), loop)


def high(samples, hz, rate, q=0.707, loop=False):
    return biquad(samples, _coefficients("high", hz, q, rate), loop)


def band(samples, hz, rate, q=1.0, loop=False):
    return biquad(samples, _coefficients("band", hz, q, rate), loop)


def moving_low(samples, points, rate):
    """A soft low-pass whose limit moves along curve(points)."""
    y, out = 0.0, []
    for x, hz in zip(samples, curve(points, len(samples))):
        y += (1.0 - math.exp(-TAU * hz / rate)) * (x - y)
        out.append(y)
    return out


def modes(parts, seconds, rate, attack=0.001):
    """A struck thing: (Hz, amplitude, decay per second) for each way it can swing."""
    n = int(seconds * rate)
    out = [0.0] * n
    for hz, amp, decay in parts:
        w, r = TAU * hz / rate, math.exp(-decay / rate)
        env, wave = amp, []
        for i in range(n):
            wave.append(env * math.sin(w * i))
            env *= r
        out = list(map(operator.add, out, wave))
    return fade(out, rate, attack, min(0.02, seconds / 4))


def bubble(hz, amp, rate, rise=0.12):
    """One bubble in water. A small one is high and short."""
    decay = 0.043 * hz + 0.0014 * hz ** 1.5
    n = min(int(5.5 / decay * rate), int(0.14 * rate))
    phase, out = 0.0, []
    for i in range(n):
        t = i / rate
        phase += hz * (1.0 + rise * decay * t) / rate
        out.append(amp * math.sin(TAU * phase) * math.exp(-decay * t))
    # It starts softly, and its end is silent.
    return fade(out, rate, 0.0008, 0.002)


def water(n, rate, rng, per_second, lowest, highest, bias=1.0, wrap=True):
    """Many bubbles at random times. With a larger `bias` more of them are large and low."""
    out, at = [0.0] * n, 0.0
    while at < n:
        hz = lowest * (highest / lowest) ** (rng.random() ** bias)
        gain = (lowest / hz) ** 0.6 * rng.uniform(0.25, 1.0)
        place(out, bubble(hz, gain, rate, rng.uniform(0.03, 0.16)), int(at), 1.0, wrap)
        at += rng.expovariate(per_second) * rate
    return out[:n]


def drift(n, rate, rng, hz, depth, loop=True):
    """A slow, uneven movement around 1.0, for things that a hand or a flow does."""
    knots = max(3, round(n / rate * hz))
    values = [rng.uniform(1.0 - depth, 1.0 + depth) for _ in range(knots)]
    out = []
    for i in range(n):
        at = i * knots / n
        k = int(at)
        a, b = values[k % knots], values[(k + 1) % knots] if loop or k + 1 < knots else values[k]
        part = (1.0 - math.cos(math.pi * (at - k))) / 2.0
        out.append(a + (b - a) * part)
    return out


def times(a, b):
    return list(map(operator.mul, a, b))


def mix(*parts):
    """(samples, gain) pairs, as long as the first one or longer."""
    out = [0.0] * max(len(samples) for samples, _ in parts)
    for samples, gain in parts:
        place(out, samples, 0, gain)
    return out


def fade(samples, rate, start, end):
    """No click at the start and at the end."""
    out = list(samples)
    a, b, n = max(1, int(start * rate)), max(1, int(end * rate)), len(out)
    for i in range(min(a, n)):
        out[i] *= 0.5 - 0.5 * math.cos(math.pi * i / a)
    for i in range(min(b, n)):
        out[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / b)
    return out


def _comb(samples, delay, back, damp, loop):
    line, pos, last, out = [0.0] * delay, 0, 0.0, []
    for turn in range(2 if loop else 1):
        out = []
        add = out.append
        for x in samples:
            y = line[pos]
            last += (y - last) * damp
            line[pos] = x + last * back
            pos += 1
            if pos == delay:
                pos = 0
            add(y)
    return out


def _allpass(samples, delay, loop):
    line, pos, out = [0.0] * delay, 0, []
    for turn in range(2 if loop else 1):
        out = []
        add = out.append
        for x in samples:
            y = line[pos]
            z = x + 0.5 * y
            line[pos] = z
            pos += 1
            if pos == delay:
                pos = 0
            add(y - 0.5 * z)
    return out


def room(samples, rate, seconds=0.35, side=0, loop=False):
    """Only the answer of a small room with wood and cloth. `side` 1 is the other ear."""
    total = [0.0] * len(samples)
    dark = high(low(samples, 3200.0, rate, loop=loop), 180.0, rate, loop=loop)
    for ms in (23.7, 28.3, 31.9, 36.1):
        delay = int((ms + side * 0.9) * rate / 1000.0)
        total = list(map(operator.add, total, _comb(dark, delay, 10.0 ** (-3.0 * delay / rate / seconds), 0.55, loop)))
    for ms in (5.3, 1.9):
        total = _allpass(total, int((ms + side * 0.3) * rate / 1000.0), loop)
    return [0.25 * s for s in total]


# --- Measures ---

def _k_weight(samples, rate):
    """About what the ear weighs (ITU-R BS.1770): less bass, a little more from 2 kHz on."""
    bass_cut = high(samples, 38.0, rate, 0.5)
    treble = high(bass_cut, 1500.0, rate)
    return [a + 0.58 * b for a, b in zip(bass_cut, treble)]


def loudness(ears, rate, whole=False):
    """In LUFS as the game plays it: the loudest 0.4 s, or the mean of the `whole` sound. A short sound counts
    as 0.4 s. `ears` is [left, right], or one list that both ears hear."""
    heard = [2.0 * s * s for s in _k_weight(ears[0], rate)]
    if len(ears) == 2:
        heard = [a / 2.0 + b * b for a, b in zip(heard, _k_weight(ears[1], rate))]
    window = int(0.4 * rate)
    if whole:
        power = sum(heard) / len(heard)
    else:
        heard += [0.0] * max(0, window - len(heard))
        total = [0.0]
        for s in heard:
            total.append(total[-1] + s)
        power = max(total[i + window] - total[i] for i in range(0, len(heard) - window + 1, max(1, window // 8))) / window
    return -0.691 + 10.0 * math.log10(max(power, 1e-12))


def peak(samples):
    return max(map(abs, samples))
