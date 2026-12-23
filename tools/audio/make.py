#!/usr/bin/env python3
"""Makes all sounds and music of the game from code: no recording, no sample library, no AI.

    python3 tools/audio/make.py           render all, write game/audio/ and the lock (needs lame and ffmpeg)
    python3 tools/audio/make.py --check   compare game/audio/ with the lock (fast, only Python); "audio: OK"
    python3 tools/audio/make.py --page    write build/sound/index.html, to listen to each sound

The effects and loops are WAV (Godot packs them as QOA), music and ambience are MP3. The generators are
deterministic: the same code gives the same samples. So the lock has the hash of the code and of each file, and
the check does not need to render. After a change in a .py file here, run the first command again.
"""
import array
import base64
import concurrent.futures
import hashlib
import html
import io
import json
import shutil
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import music
import sfx
import synth

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "audio"
LOCK = ROOT / "tools" / "audio" / "audio.lock.json"
SOURCES = ("synth.py", "sfx.py", "music.py", "make.py")
PAGE = ROOT / "build" / "sound" / "index.html"
# For all audio files in the package.
MAX_BYTES = 3_000_000
# Samples before and after the loop points of a WAV.
GUARD = 64
KBPS = {"counter": 88, "making": 88, "ambience": 40}
LOOP_IMPORT = {"loop": "true", "loop_offset": "0", "bpm": "0", "beat_count": "0", "bar_beats": "4"}


class AudioError(Exception):
    pass


def to_pcm(ears, rate, target, whole):
    """16-bit samples at the loudness `target`, both ears after each other in time."""
    gain = 10.0 ** ((target - synth.loudness(ears, rate, whole)) / 20.0)
    out = array.array("h", bytes(2 * len(ears) * len(ears[0])))
    for side, ear in enumerate(ears):
        out[side::len(ears)] = array.array("h", [round(max(-1.0, min(1.0, s * gain)) * 32767) for s in ear])
    return out


def wav_bytes(pcm, rate, channels, is_loop=False):
    data = io.BytesIO()
    frames = len(pcm) // channels
    if is_loop:
        # Between two samples, Godot also reads the ones beside them, past the end of the loop. So the file
        # goes on for a moment on both sides, or there is a click at each turn.
        pcm = pcm[-GUARD * channels:] + pcm + pcm[:GUARD * channels]
    with wave.open(data, "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())
    out = data.getvalue()
    if is_loop:
        # The loop points are in the file (a "smpl" chunk), and Godot reads them at the import.
        numbers = array.array("I", [0, 0, 1_000_000_000 // rate, 60, 0, 0, 0, 1, 0, 0, 0, GUARD, GUARD + frames, 0, 0])
        chunk = b"smpl" + (len(numbers) * 4).to_bytes(4, "little") + numbers.tobytes()
        out = out[:4] + (len(out) - 8 + len(chunk)).to_bytes(4, "little") + out[8:] + chunk
    return out


def measure(pcm, rate, channels, is_loop, whole=False):
    """What can be known without an ear. `edge` is the jump at the start and the end, or at the seam of a
    loop, as a part of the largest jump inside the sound."""
    ears = [[s / 32767.0 for s in pcm[side::channels]] for side in range(channels)]
    edge = 0.0
    for ear in ears:
        inside = max(abs(b - a) for a, b in zip(ear, ear[1:]))
        edge = max(edge, (abs(ear[0] - ear[-1]) if is_loop else max(abs(ear[0]), abs(ear[-1]))) / inside)
    return {
        "seconds": round(len(ears[0]) / rate, 3), "peak": round(max(map(synth.peak, ears)), 3),
        "loudness": round(synth.loudness(ears, rate, whole), 1),
        "offset": round(max(abs(sum(ear) / len(ear)) for ear in ears), 5), "edge": round(edge, 3),
    }


def faults(name, facts, limit):
    found = []
    if facts["peak"] > limit:
        found.append(f"{name}: the peak {facts['peak']} is over {limit}")
    if facts["offset"] > 0.002:
        found.append(f"{name}: it has an offset of {facts['offset']}")
    if facts["edge"] > 1.0:
        found.append(f"{name}: a click at the start, the end or the seam ({facts['edge']})")
    return found


def render(name):
    """(path in game/audio, PCM, rate, channels, is a loop) for one sound."""
    if name in sfx.EFFECTS:
        return f"sfx/{name}.wav", to_pcm([sfx.render(name)], sfx.RATE, sfx.EFFECTS[name][1], False), sfx.RATE, 1, False
    if name in sfx.LOOPS:
        return f"loops/{name}.wav", to_pcm([sfx.render(name)], sfx.RATE, sfx.LOOPS[name][1], False), sfx.RATE, 1, True
    if name == "ambience":
        return "music/ambience.mp3", to_pcm([music.render_ambience()], music.RATE, music.AMBIENCE_LOUDNESS, True), music.RATE, 1, True
    return f"music/{name}.mp3", to_pcm(music.render_track(name), music.RATE, music.TRACKS[name]["loudness"], True), music.RATE, 2, True


def encode(pcm, rate, channels, kbps):
    """MP3 with the LAME tag. Its numbers let Godot cut the silence that MP3 adds, so the loop has no gap."""
    with tempfile.TemporaryDirectory() as folder:
        source, target = Path(folder) / "a.wav", Path(folder) / "a.mp3"
        source.write_bytes(wav_bytes(pcm, rate, channels))
        mode = ["-m", "j" if channels == 2 else "m"]
        subprocess.run(["lame", "--quiet", *mode, "--resample", str(rate / 1000), "--cbr", "-b", str(kbps), "-q", "0", "--noreplaygain", str(source), str(target)], check=True)
        back = subprocess.run(["ffmpeg", "-v", "error", "-i", str(target), "-f", "s16le", "-"], capture_output=True, check=True).stdout
        decoded = array.array("h", back)
        if len(decoded) != len(pcm):
            raise AudioError(f"the MP3 has {len(decoded)} samples and not {len(pcm)}: the loop has a gap")
        return target.read_bytes(), decoded


def write_import(path):
    """Switches the loop of an MP3 on, and keeps all else that Godot wrote."""
    file = Path(f"{path}.import")
    if file.exists():
        lines = [f"{key}={LOOP_IMPORT.get(key)}" if (key := line.split("=")[0]) in LOOP_IMPORT else line for line in file.read_text().splitlines()]
    else:
        lines = ["[remap]", "", 'importer="mp3"', 'type="AudioStreamMP3"', "", "[deps]", "",
                 f'source_file="res://{path.relative_to(ROOT / "game").as_posix()}"', "", "[params]", ""]
        lines += [f"{key}={value}" for key, value in LOOP_IMPORT.items()]
    file.write_text("\n".join(lines) + "\n")


def make_one(name):
    path, pcm, rate, channels, is_loop = render(name)
    if path.endswith(".wav"):
        data = wav_bytes(pcm, rate, channels, is_loop)
        facts = measure(pcm, rate, channels, is_loop)
    else:
        data, decoded = encode(pcm, rate, channels, KBPS[name])
        facts = measure(decoded, rate, channels, is_loop, True)
        facts["samples"] = len(pcm) // channels
    return path, data, facts


def source_hash():
    return hashlib.sha256(b"".join((ROOT / "tools" / "audio" / name).read_bytes() for name in SOURCES)).hexdigest()


def generate():
    if shutil.which("lame") is None or shutil.which("ffmpeg") is None:
        raise AudioError("lame and ffmpeg are needed to make the MP3 files (brew install lame ffmpeg)")
    problems = music.check_score()
    if problems:
        raise AudioError("\n".join(problems))
    lock = {"source": source_hash(), "files": {}}
    names = [*music.TRACKS, "ambience", *sfx.EFFECTS, *sfx.LOOPS]
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        for path, data, facts in sorted(pool.map(make_one, names)):
            problems += faults(path, facts, sfx.PEAK + 0.001)
            (OUT / path).parent.mkdir(parents=True, exist_ok=True)
            (OUT / path).write_bytes(data)
            if path.endswith(".mp3"):
                write_import(OUT / path)
            lock["files"][path] = {"sha256": hashlib.sha256(data).hexdigest(), **facts}
            print(f"audio: {path:26} {len(data):8} bytes  {facts}")
    if problems:
        raise AudioError("\n".join(problems))
    LOCK.write_text(json.dumps(lock, indent=1) + "\n")


def check():
    try:
        lock = json.loads(LOCK.read_text())
    except (OSError, ValueError) as error:
        raise AudioError(f"cannot read the lock: {error}")
    problems = music.check_score()
    if lock["source"] != source_hash():
        problems.append("the code in tools/audio/ is newer than the sounds: run python3 tools/audio/make.py")
    here = {path.relative_to(OUT).as_posix() for path in [*OUT.rglob("*.wav"), *OUT.rglob("*.mp3")]}
    for path in sorted(here ^ set(lock["files"])):
        problems.append(f"{path}: it is {'not in the lock' if path in here else 'missing'}")
    for path in sorted(here & set(lock["files"])):
        if hashlib.sha256((OUT / path).read_bytes()).hexdigest() != lock["files"][path]["sha256"]:
            problems.append(f"{path}: it is not the file of the lock")
        problems += faults(path, lock["files"][path], sfx.PEAK + 0.001)
        if path.endswith(".mp3") and "\nloop=true\n" not in Path(f"{OUT / path}.import").read_text():
            problems.append(f"{path}: the loop is off in its .import file")
    # Godot packs a WAV as QOA: 3.2 bits for each 16-bit sample.
    size = sum((OUT / path).stat().st_size * (1.0 if path.endswith(".mp3") else 0.2) for path in here)
    if size > MAX_BYTES:
        problems.append(f"all audio needs {size:.0f} bytes in the package, more than {MAX_BYTES}")
    if problems:
        raise AudioError("\n".join(problems))
    print(f"audio: OK ({len(here)} files, about {size / 1e6:.2f} MB in the package)")


def write_page():
    """One file with all sounds in it, so it also opens without a server."""
    files = json.loads(LOCK.read_text())["files"]
    groups = {"music": "Music and ambience", "sfx": "Sounds", "loops": "Loops (they go on until you stop them)"}
    words = {"counter": "Title and counter.", "making": "While a drink is made: quieter, with more space.",
             "ambience": "The quiet room. In the game it is always under the music."}
    parts = []
    for group, title in groups.items():
        rows = []
        for path, facts in files.items():
            name = Path(path).stem
            if not path.startswith(group):
                continue
            about = words.get(name)
            if about is None:
                generator = (sfx.EFFECTS.get(name) or sfx.LOOPS.get(name))[0]
                about = " ".join((generator.__doc__ or "A star of the result.").split())
            kind = "audio/mpeg" if path.endswith("mp3") else "audio/wav"
            data = base64.b64encode((OUT / path).read_bytes()).decode()
            start = GUARD / sfx.RATE if group == "loops" else 0.0
            rows.append(f'<tr><td><button data-loop="{int(group != "sfx")}" data-start="{start}" data-end="{start + facts["seconds"]}" data-sound="data:{kind};base64,{data}">{name}</button></td>'
                        f'<td>{html.escape(about)}</td><td>{facts["seconds"]:.1f} s</td><td>{facts["loudness"]}</td><td>{facts["peak"]}</td></tr>')
        parts.append(f"<h2>{title}</h2><table><tr><th>Play</th><th>What it is</th><th>Length</th><th>LUFS</th><th>Peak</th></tr>{''.join(rows)}</table>")
    PAGE.parent.mkdir(parents=True, exist_ok=True)
    PAGE.write_text(PAGE_HTML.replace("@@", "".join(parts)))
    print(f"audio: wrote {PAGE.relative_to(ROOT)}")


PAGE_HTML = """<!DOCTYPE html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Coffee Art Lover: sounds</title><style>
body{font:17px/1.45 Georgia,serif;background:#f3e5d1;color:#3a1d12;max-width:60rem;margin:0 auto;padding:1rem 1rem 6rem}
table{border-collapse:collapse;width:100%}th{text-align:left}td,th{padding:.3rem .5rem;border-bottom:1px solid #d9c3a3}
button{font:inherit;min-width:9.5rem;min-height:2.75rem;border:2px solid #6b3b22;border-radius:.6rem;background:#fff7e8;color:inherit;cursor:pointer}
button:focus-visible{outline:3px solid #b2452b;outline-offset:2px}button[aria-pressed=true]{background:#6b3b22;color:#fff7e8}
#stop{position:fixed;right:1rem;bottom:1rem}</style>
<h1>Coffee Art Lover: sounds</h1>
<p>Press a name to play it. Press a loop again to stop it. You can play the music, the ambience and some sounds together: this is
their balance in the game with both settings on High.</p>@@<button id="stop">Stop all</button><script>
const audio = new AudioContext(), playing = new Map();
const stop = (b) => { playing.get(b)?.stop(); playing.delete(b); b.setAttribute('aria-pressed', false); };
for (const b of document.querySelectorAll('[data-sound]')) b.onclick = async () => {
  audio.resume();
  if (playing.has(b)) { stop(b); if (b.dataset.loop === '1') return; }
  b.data ??= await audio.decodeAudioData(await (await fetch(b.dataset.sound)).arrayBuffer());
  const s = audio.createBufferSource();
  s.buffer = b.data; s.loop = b.dataset.loop === '1'; s.loopStart = Number(b.dataset.start); s.loopEnd = Number(b.dataset.end);
  s.onended = () => { if (playing.get(b) === s) stop(b); };
  s.connect(audio.destination); s.start(0, s.loopStart); playing.set(b, s); b.setAttribute('aria-pressed', true);
};
document.getElementById('stop').onclick = () => { for (const b of [...playing.keys()]) stop(b); };
</script></html>
"""


def main():
    commands = {(): generate, ("--check",): check, ("--page",): write_page}
    command = commands.get(tuple(sys.argv[1:]))
    if command is None:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        command()
    except AudioError as error:
        print(f"audio: FAILED\n{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
