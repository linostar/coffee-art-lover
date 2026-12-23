"""The music and the ambience: a written score for a very small jazz group, and the players.

Two tracks in F major, 4/4 with swing: `counter` (title and shop, 84 beats a minute, AABA) and `making`
(66, half as many notes). Both are made of one MOTIF: up a third, up a step, down to the middle.
An electric piano plays four-note chords, an upright bass has two notes in a bar, brushes move on a
drum, and a nylon guitar says the motif and then leaves room.

Each track is rendered into a buffer that is one loop long, and tails wrap around, so it has no seam.
check_score() reads the written score: each chord note must belong to its chord, each voice moves only a
little, the bass says the root, and the guitar fits the chord on the strong beats.
"""
import math
import operator
import random

from synth import (TAU, band, bubble, drift, fade, high, low, modes, noise, place, room, shape, times)

# MP3 at this rate keeps all up to 14 kHz. Nothing here is higher.
RATE = 32000
BEATS = 4
# Where the second of two swung eighths is, in a beat.
SWING = 0.63
NOTE_NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


class ScoreError(Exception):
    pass


def midi(note):
    """'C4' is 60, 'F#3' is 54, 'Bb4' is 70."""
    return NOTE_NAMES[note[0]] + note.count("#") - note[1:].count("b") + 12 * (int(note[-1]) + 1)


def hertz(note):
    return 440.0 * 2.0 ** ((midi(note) - 69) / 12.0)


# --- The score ---

# The notes that a chord can have, in half steps over its root. No voicing has another note.
QUALITIES = {
    "maj9": (0, 2, 4, 7, 11), "69": (0, 2, 4, 7, 9), "m9": (0, 2, 3, 7, 10), "9": (0, 2, 4, 7, 10),
    "13": (0, 2, 4, 7, 9, 10), "13sus": (0, 2, 5, 7, 9, 10), "7b9": (0, 1, 4, 7, 10),
}
# Four notes, low to high. The bass has the root. Two places for the most used ones, so that no voice jumps.
VOICINGS = {
    "Fmaj9": "A3 C4 E4 G4", "Fmaj9/low": "G3 A3 C4 E4", "F69": "G3 A3 C4 D4",
    "Dm9": "A3 C4 E4 F4", "Dm9/low": "F3 A3 C4 E4",
    "Gm9": "Bb3 D4 F4 A4", "Gm9/low": "F3 A3 Bb3 D4", "Gm9/mid": "G3 Bb3 D4 F4",
    "C13": "Bb3 D4 E4 A4", "C13/low": "E3 A3 Bb3 D4", "C13sus": "F3 A3 Bb3 D4", "C9": "G3 Bb3 D4 E4",
    "Am9": "G3 C4 E4 G4", "Am9/low": "E3 G3 B3 C4", "D7b9": "F#3 A3 C4 Eb4", "D7b9/high": "A3 C4 Eb4 F#4",
    "Cm9": "G3 Bb3 D4 Eb4", "F9": "G3 A3 C4 Eb4", "Bbmaj9": "F3 A3 C4 D4", "Eb9": "F3 G3 Bb3 Db4",
    "G13": "F3 A3 B3 E4",
}
# From one chord to the next, no voice moves more than this.
LARGEST_STEP = 4

# A bar has one chord, or two with half a bar each.
COUNTER_CHORDS = [
    "Fmaj9", "Dm9", "Gm9", "C13", "Am9", "D7b9/high", "Gm9/mid", "C9",
    "Fmaj9/low", "Dm9/low", "Gm9/low", "C13/low", "Am9/low D7b9", "Gm9/low C13/low", "F69", "Cm9 F9",
    "Bbmaj9", "Eb9", "Am9/low", "Dm9/low", "G13", "G13", "Gm9/low", "C13/low",
    "Fmaj9/low", "Dm9/low", "Gm9/low", "C13/low", "Am9/low D7b9", "Gm9/low C13/low", "F69", "Gm9/mid C9",
]
MAKING_CHORDS = [
    "Fmaj9/low", "F69", "Bbmaj9", "Bbmaj9", "Gm9/low", "C13sus", "Fmaj9/low", "Dm9/low",
    "Bbmaj9", "Am9/low", "Gm9/low", "C13/low", "Am9/low", "Dm9/low", "G13", "C13sus",
    "Fmaj9/low", "F69", "Bbmaj9", "Eb9", "Am9/low", "Gm9/low", "C13sus", "C13/low",
]

# The guitar: eight steps (swung eighths) in a bar. '-' holds a note, '.' is a rest.
MOTIF = ["A4 - C5 - D5 - - -", "A4 - - - - . . ."]
MOTIF_ANSWER = ["G4 - Bb4 - C5 - - -", "A4 - - - - . . ."]
REST = ["........"]
COUNTER_GUITAR = (
    MOTIF + MOTIF_ANSWER + [". . . . E5 - - C5", "Eb5 - - - C5 - . .", "D5 - - Bb4 - - - -", "- . . . . . . ."]
    + MOTIF + MOTIF_ANSWER + [". . C5 - . . A4 -", "Bb4 - - - A4 - . .", "G4 - - - A4 - - -", "- . . . . . . ."]
    + [". . . . D5 - - C5", "Bb4 - - - G4 - - -", "- . . . . . . .", ". . . . C5 - - A4", "B4 - - - - - . .", ". . . . E5 - - D5", "D5 - - - Bb4 - - -", "A4 - - - . . . ."]
    + MOTIF + MOTIF_ANSWER + [". . C5 - . . Eb5 -", "D5 - - - Bb4 - A4 -", "G4 - - - A4 - - -", "- - - . . . . ."]
)
MAKING_GUITAR = (
    MOTIF + REST * 2 + MOTIF_ANSWER + REST * 2
    + [". . . . D5 - - -", "C5 - - - - - - -", "Bb4 - - - - - - .", "A4 - - - - - . ."] + REST * 4
    + MOTIF + REST * 2 + [". . . . E5 - - -", "D5 - - - Bb4 - - -", "A4 - - - - - . .", "........"]
)

# The piano: the steps of the bar where it plays, and for how many steps. A bar with two chords has its own.
COMPS = {
    "long": ((0, 7),), "charleston": ((0, 2), (3, 4)), "late": ((1, 6),), "push": ((0, 3), (5, 2)), "two": ((0, 3), (4, 3)),
}
COUNTER_COMPS = [
    "long", "charleston", "late", "push", "charleston", "late", "long", "charleston",
    "long", "push", "charleston", "late", "two", "two", "long", "two",
    "long", "late", "charleston", "push", "long", "charleston", "late", "push",
    "long", "charleston", "late", "push", "two", "two", "long", "two",
]
MAKING_COMPS = ["long", "late"] * 12

TRACKS = {
    "counter": {
        "bpm": 84, "chords": COUNTER_CHORDS, "guitar": COUNTER_GUITAR, "comps": COUNTER_COMPS, "loudness": -23.0,
        "piano": 0.15, "guitar_gain": 0.50, "bass_gain": 0.30, "brush": 0.15, "walks": True, "wet": 0.22,
    },
    "making": {
        "bpm": 66, "chords": MAKING_CHORDS, "guitar": MAKING_GUITAR, "comps": MAKING_COMPS, "loudness": -26.5,
        "piano": 0.17, "guitar_gain": 0.42, "bass_gain": 0.27, "brush": 0.07, "walks": False, "wet": 0.34,
    },
}


def root_of(chord):
    """'Bbmaj9/low' -> ('Bb', 'maj9')."""
    name = chord.split("/")[0]
    size = 2 if name[1] in "b#" else 1
    return name[:size], name[size:]


def chords_of(bar):
    """(chord, first beat, beats) for each chord of a bar."""
    names = bar.split()
    long = BEATS // len(names)
    return [(name, i * long, long) for i, name in enumerate(names)]


def notes_of(bars):
    """(note, first step, steps) for each note of a written line."""
    steps = [step for bar in bars for step in (bar.split() if " " in bar else list(bar))]
    found = []
    for i, step in enumerate(steps):
        if step in "-.":
            continue
        end = i + 1
        while end < len(steps) and steps[end] == "-":
            end += 1
        found.append((step, i, end - i))
    return found, len(steps)


def bass_line(track):
    """(note, first beat, beats): the root on one, and the fifth or the way to the next root on three."""
    chords = [(name, bar * BEATS + beat, long) for bar, text in enumerate(track["chords"]) for name, beat, long in chords_of(text)]
    line = []
    for i, (name, beat, long) in enumerate(chords):
        root = bass_midi(name)
        goal = bass_midi(chords[(i + 1) % len(chords)][0])
        fifth = root + 7 if root + 7 <= 45 else root - 5
        if long == 2:
            line.append((root, beat, 2))
        elif not track["walks"]:
            # Every second bar has only the root.
            line += [(root, beat, 4)] if (beat // BEATS) % 2 == 0 else [(root, beat, 2.5), (fifth, beat + 3, 1)]
        elif (beat // BEATS) % 2 == 0 or goal == root:
            line += [(root, beat, 2), (fifth, beat + 2, 2)]
        else:
            # A half step over or under the next root, where the hand is now.
            line += [(root, beat, 2), (fifth, beat + 2, 1), (goal + (1 if fifth > goal else -1), beat + 3, 1)]
    return line


def bass_midi(chord):
    """The root between E1 and Eb2."""
    pitch = midi(root_of(chord)[0] + "1")
    return pitch if pitch >= 28 else pitch + 12


def check_score():
    """Returns the problems of the written score."""
    problems = []
    for name, track in TRACKS.items():
        played = []
        for number, bar in enumerate(track["chords"]):
            for chord, beat, _ in chords_of(bar):
                where = f"{name}, bar {number + 1}, {chord}"
                root, quality = root_of(chord)
                allowed = {(midi(root + "4") + step) % 12 for step in QUALITIES[quality]}
                voices = [midi(note) for note in VOICINGS[chord].split()]
                if any(voice % 12 not in allowed for voice in voices):
                    problems.append(f"{where}: a note does not belong to the chord")
                # The third and the seventh (or what stands for them) make the colour of a chord.
                third = {"m9": 3, "13sus": 5}.get(quality, 4)
                if (midi(root + "4") + third) % 12 not in {voice % 12 for voice in voices}:
                    problems.append(f"{where}: no third")
                if voices != sorted(set(voices)) or voices[0] < 52 or voices[-1] > 69:
                    problems.append(f"{where}: the voices cross, or are too low or too high")
                played.append((where, voices))
        for (_, before), (where, after) in zip(played[-1:] + played[:-1], played):
            moves = [abs(b - a) for a, b in zip(before, after)]
            if max(moves) > LARGEST_STEP:
                problems.append(f"{where}: a voice moves {max(moves)} half steps")
        roots = {beat: pitch for pitch, beat, _ in bass_line(track)}
        for number, bar in enumerate(track["chords"]):
            for chord, beat, _ in chords_of(bar):
                if (roots.get(number * BEATS + beat, -1) - midi(root_of(chord)[0] + "1")) % 12 != 0:
                    problems.append(f"{name}, bar {number + 1}: the bass does not say the root of {chord}")
        notes, steps = notes_of(track["guitar"])
        if steps != len(track["chords"]) * 8 or len(track["comps"]) != len(track["chords"]):
            problems.append(f"{name}: the parts do not have the same length")
            continue
        for note, step, long in notes:
            chord = next(c for c, beat, beats in chords_of(track["chords"][step // 8]) if beat * 2 <= step % 8 < (beat + beats) * 2)
            root, quality = root_of(chord)
            over = (midi(note) - midi(root + "1")) % 12
            # A long note, or one on beat one or three, is a note of the chord, or its sixth or eleventh.
            fits = over in QUALITIES[quality] or over == 9 or (over == 5 and 3 in QUALITIES[quality])
            if (long >= 3 or step % 4 == 0) and not fits:
                problems.append(f"{name}, bar {step // 8 + 1}: {note} does not fit {chord}")
        sounding = sum(long for _, _, long in notes) / steps
        if sounding > 0.72:
            problems.append(f"{name}: the guitar has no rest ({sounding:.0%})")
        text = " ".join(track["guitar"])
        if text.count(" ".join(MOTIF)) < 2:
            problems.append(f"{name}: the motif is not there two times")
    return problems


# --- The players ---

_NOTES = {}


def tone(kind, pitch, seconds, build):
    key = (kind, round(pitch, 2), round(seconds, 3))
    if key not in _NOTES:
        _NOTES[key] = build(pitch, seconds)
    return _NOTES[key]


def piano(hz, seconds):
    """An old electric piano, played softly: almost a sine, with a warm second partial and no bright tine."""
    parts = [(hz, 1.0, 0.9), (hz * 2.0, 0.27, 1.5), (hz * 3.0, 0.10, 2.4), (hz * 4.01, 0.04, 4.5), (hz * 7.1, 0.012, 40.0)]
    return fade(modes(parts, seconds + 0.22, RATE, 0.007), RATE, 0.0, 0.20)


def guitar(hz, seconds):
    """A nylon string, plucked with the finger over the hole."""
    parts = []
    for k in range(1, 10):
        if hz * k > 6000:
            break
        parts.append((hz * k * (1 + 0.00006 * k * k), abs(math.sin(math.pi * k * 0.22)) / k ** 1.45, 1.1 + 0.8 * k + hz * 0.0009 * k))
    body = modes(parts, seconds + 0.16, RATE, 0.003)
    # The finger and the wood.
    place(body, modes([(108, 0.10, 32), (212, 0.07, 40)], 0.12, RATE, 0.002), 0)
    return fade(body, RATE, 0.0, 0.15)


def bass(hz, seconds):
    """An upright bass: the string gives most of its sound at once, and the high partials go first. A small
    speaker has no 50 Hz, so partials 2 to 5 carry the note."""
    parts = [(hz * k, amp, 0.9 + 0.75 * k) for k, amp in ((1, 0.75), (2, 0.62), (3, 0.34), (4, 0.16), (5, 0.09), (6, 0.04))]
    body = modes(parts, seconds + 0.10, RATE, 0.010)
    place(body, modes([(hz * 9.3, 0.03, 60), (172, 0.10, 45)], 0.08, RATE, 0.002), 0)
    return fade(body, RATE, 0.0, 0.10)


def brush_sweep(rng, seconds, hz):
    n = int(seconds * RATE)
    air = low(high(noise(n, rng), 700, RATE), hz, RATE)
    return shape(air, [(0, 0), (0.35, 1), (0.6, 0.55), (1, 0)])


def brush_tap(rng):
    n = int(0.16 * RATE)
    return shape(low(high(noise(n, rng), 350, RATE), 3600, RATE), [(0, 0), (0.03, 1), (0.2, 0.35), (1, 0)])


def loop_length(name):
    track = TRACKS[name]
    return round(len(track["chords"]) * BEATS * 60.0 / track["bpm"] * RATE)


def render_track(name):
    """[left, right], exactly one loop long, before the loudness is set."""
    track, rng = TRACKS[name], random.Random("coffee/music/" + name)
    beat, size = 60.0 / track["bpm"], loop_length(name)
    keys_part, others, centre = [0.0] * size, [0.0] * size, [0.0] * size

    def when(step, late=0.0):
        """The sample of a swung eighth, a few milliseconds away from it like a hand."""
        on = step // 2 + (SWING if step % 2 else 0.0)
        return round((on * beat + late + rng.gauss(0.0, 0.005)) * RATE)

    for number, bar in enumerate(track["chords"]):
        chords = chords_of(bar)
        for step, long in COMPS[track["comps"][number]]:
            chord = next(c for c, first, beats in chords if first * 2 <= step < (first + beats) * 2)
            touch = rng.uniform(0.75, 1.0) * (0.8 if step % 2 else 1.0)
            for voice, note in enumerate(VOICINGS[chord].split()):
                # The hand rolls the chord a little, and the top note leads.
                sound = tone("piano", hertz(note), long * beat / 2, piano)
                place(keys_part, sound, when(number * 8 + step, 0.011 * voice), touch * (0.8, 0.75, 0.85, 1.0)[voice], True)
    for note, step, long in notes_of(track["guitar"])[0]:
        sound = tone("guitar", hertz(note), max(1.0, long * beat / 2), guitar)
        place(others, sound, when(step, 0.012), rng.uniform(0.75, 1.0) * (0.8 if step % 2 else 1.0), True)
    for pitch, first, beats in bass_line(track):
        sound = tone("bass", 440.0 * 2.0 ** ((pitch - 69) / 12.0), beats * beat * 0.93, bass)
        place(centre, sound, when(first * 2), track["bass_gain"] * rng.uniform(0.85, 1.0), True)
    brushes = [0.0] * size
    for first in range(len(track["chords"]) * BEATS):
        strong = 1.0 if first % 2 else 0.7
        place(brushes, brush_sweep(rng, beat * rng.uniform(0.95, 1.15), 2600 + 500 * (first % 2)), when(first * 2, -0.05), strong, True)
        if track["walks"] and first % 2:
            place(brushes, brush_tap(rng), when(first * 2), 0.8, True)
    # The piano moves slowly between the ears, like the old amplifiers did.
    turns = round(size / RATE * 0.7)
    sway = [0.16 * math.sin(TAU * turns * i / size) for i in range(size)]
    dry_keys = low(keys_part, 3400, RATE, loop=True)
    ears = []
    for side in (-1, 1):
        ear = [track["piano"] * k * (1 + side * s) for k, s in zip(dry_keys, sway)]
        for part, gain in ((others, track["guitar_gain"] * (1 + 0.18 * side)), (centre, 1.0), (brushes, track["brush"] * (1 - 0.22 * side))):
            ear = list(map(operator.add, ear, [gain * s for s in part]))
        send = [track["piano"] * k + track["guitar_gain"] * o + 0.12 * c for k, o, c in zip(dry_keys, others, centre)]
        back = room(send, RATE, 1.1, (side + 1) // 2, True)
        ear = list(map(operator.add, ear, [track["wet"] * s for s in back]))
        ears.append(high(ear, 32, RATE, loop=True))
    return ears


# --- Ambience ---

AMBIENCE_SECONDS = 47


def render_ambience():
    """A quiet room: soft air, and rarely a cup, a chair or a cloth, all far away. No voices.
    Its length has no common part with the music, so the two never repeat together."""
    rng, n = random.Random("coffee/ambience"), AMBIENCE_SECONDS * RATE
    air = low(noise(n, rng), 260, RATE, 0.6, True)
    air = times(low(air, 420, RATE, 0.6, True), drift(n, RATE, rng, 0.25, 0.3))
    hush = times(band(noise(n, rng), 900, RATE, 0.4, True), drift(n, RATE, rng, 0.2, 0.5))
    buf = [1.5 * a + 0.05 * b for a, b in zip(air, hush)]
    far = [0.0] * n
    # Seconds, and the pitch of the cup.
    for when, up, gain in ((4.3, 1.0, 0.8), (4.52, 1.05, 0.35), (15.8, 0.86, 0.6), (27.1, 1.13, 0.7), (27.24, 1.1, 0.3), (27.9, 1.16, 0.2), (39.6, 0.93, 0.55)):
        cup = modes([(1240 * up, 0.8, 30), (2080 * up, 0.35, 42), (330, 0.4, 60)], 0.3, RATE)
        place(far, cup, int(when * RATE), gain, True)
    # A cloth over the counter, and a chair on wood.
    for when, long, hz, gain in ((9.5, 0.7, 700, 0.35), (10.4, 0.6, 760, 0.28), (21.0, 0.5, 260, 0.6), (33.4, 0.8, 640, 0.3), (43.2, 0.45, 240, 0.5)):
        move = shape(band(noise(int(long * RATE), rng), hz, RATE, 0.9), [(0, 0), (0.4, 1), (0.7, 0.4), (1, 0)])
        place(far, move, int(when * RATE), gain, True)
    # Something is poured, once.
    for i in range(16):
        place(far, bubble(rng.uniform(420, 900), 0.12, RATE, 0.1), int((35.5 + i * 0.07 + rng.uniform(0, 0.03)) * RATE), 1.0, True)
    far = low(far, 1900, RATE, loop=True)
    back = room(far, RATE, 0.8, 0, True)
    return high([a + 0.16 * b + 0.42 * c for a, b, c in zip(buf, far, back)], 45, RATE, loop=True)


AMBIENCE_LOUDNESS = -39.0
