# Contributing

Notes for people who want to change, test or build the game. To play it, see [README.md](README.md).

The game runs on the desktop and in desktop and mobile browsers, in landscape.

You need Godot 4.7.1 with its web export templates. The web tests also need Node and Google Chrome.
Run all commands from the root folder of the repository.

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
```

**First, import the project.** Do this on a fresh clone, before you play or run the tests, and again
after you add a script with a `class_name`. The first import prints errors about fonts and classes that are
not ready yet: run it two times, and the second run is clean. `tools/validate.sh` does this for you.

```sh
"$GODOT" --headless --path game --import
"$GODOT" --headless --path game --import
"$GODOT" --path game    # play
```

| Task | Command |
|------|---------|
| Run tests (`filter` is part of a file name, optional) | `"$GODOT" --headless --path game --fixed-fps 60 --script "$PWD/tools/run_tests.gd" -- filter` |
| Run all checks | `tools/validate.sh` |
| Run all checks, export to `build/web/`, test a debug and a release build in Chrome | `tools/build_web.sh` |
| Play the browser version at `http://localhost:8000` (after `build_web.sh`) | `python3 -m http.server -d build/web` |
| Make complete drinks in Chrome (about 6 minutes, after `build_web.sh`) | `node tools/e2e_web.mjs` |
| Paint the pictures of `game/art/` again, see [tools/paint/README.md](tools/paint/README.md) | `tools/paint/paint.sh` |
| Make all sounds and music again (needs Python 3, lame and ffmpeg). `--page` makes `build/sound/index.html` to listen to them | `python3 tools/audio/make.py` |

Logs are in `build/logs/` and browser screenshots are in `build/smoke/` and `build/e2e/`.
