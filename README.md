# Coffee Art Lover

A cosy 2D coffee shop game. You make each drink from bean to cup, and each step is a small puzzle.
It runs in desktop and mobile browsers, in landscape. The design is in `docs/spec.md`, and the build contract is in `docs/plan.md`.

You need Godot 4.7.1 with its web export templates. The web test also needs Node and Google Chrome.
Run all commands from this folder.

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
```

**First, import the project once.** Do this on a fresh clone, before you play or run the tests, and again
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
| Make complete drinks in Chrome (about 6 minutes, after `build_web.sh`) | `node tools/e2e_web.mjs` |

Logs are in `build/logs/` and browser screenshots are in `build/smoke/` and `build/e2e/`.

## Licence

MIT; see `LICENSE`. The fonts are not covered by it: each has its own licence (SIL Open Font License 1.1), kept next to the font file.
