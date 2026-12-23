# The painter

It bakes the pictures of `game/art/` and writes their places to `game/data/pictures.json`.

```sh
tools/paint/paint.sh            # all pictures, about 10 seconds
tools/paint/paint.sh extract    # only the pictures whose name starts with "extract"
tools/paint/paint.sh --places   # only pictures.json, without painting, a window or the GPU
```

It needs the GPU, so it opens a small window. The same shader gives the same picture. This folder is
a Godot project of its own, so nothing here can enter the export of the game.

| File | Content |
|---|---|
| `under_<name>.gdshader` | The underpainting: a plain, lit version of the scene. One file for each scene |
| `paint.gdshaderinc` | Palette, light, materials and things that all scenes share |
| `strokes.gdshader` | The brush strokes. They take colour and direction from the underpainting |
| `bake.gd` | Runs the steps. The keys of a `BAKE` line are at its top |
| `build/paint/<name>_under.png`, `<name>.png` | The underpainting and the lossless picture, to look at |

## Places

The `BAKE` lines are the only source of the places. The game reads them with `Art.place(name)` from
`pictures.json`, and `Art.picture_rect()` uses them by itself. Never copy a place into the game code, and
never edit the file. After a change of a `BAKE` line, bake the picture again: that also writes the file.
`tests/test_art.gd` fails when the file is old.

## Paint a station

1. Copy `under_extract.gdshader` to `under_<id>.gdshader`. Keep `room(p)` as the first line and
   `evening_side(col, s)` as the last one: they make all stations one place.
2. Write the picture in the comment: `// BAKE <id> -160 -120 1600 960`. That is the stage with a border of
   160 and 120 units, for wide phones and tablets.
3. Paint only what never changes. What shows a rule (level, mark, zone, needle, number) stays live.
   Take the places from the constants of the station.
4. Bake it, look at `build/paint/<id>.png` with the Read tool, correct it, bake it again.
5. In the station: `Art.backdrop(self, &"<id>")` in `_ready()`. Then the live parts, see the top of
   `game/scripts/ui/art.gd`. `extract.gd` is the example.
6. Run the import (`"$GODOT" --headless --path game --import`). The first bake writes the import
   settings (lossy, 0.88). Copy the `.webp` files and their `.import` files. A full picture has three
   upright strips (`<id>`, `<id>_2`, `<id>_3`), because one large picture stops a slow phone for 0.15 s.
7. Add the scene to `PAINTED` in `tests/test_art.gd`.

## How to get a good underpainting

| Point | Rule |
|---|---|
| Coordinates | `s` is straight. `p = wob(s, 2.2)` has the hand-drawn wobble. Use `p` for things, and `s` for an edge that must meet a live part |
| Shapes | Distances: `box`, `oval`, `disk`, `seg`, `limb` (a tapered line), `taper`. `smin` joins two shapes softly |
| Order | From the back to the front. For each thing: first `cast()` (its shadow, moved right and down), then `put()` |
| Light on a round thing | `lit(colour, form(d, r))` for every shape, or `ramp(dark, middle, light, tube(x))` for a cylinder |
| Hard light edges in a shape | `form()` shows the middle line of a long shape. Make `r` smaller, or take the light from a simpler shape |
| Metal, wood, tiles | `steel(t)`, `old_brass(t)`, `oak(p, plank)`, `tiles(p)`. Do not mix your own |
| Paper with text | `sheet()`. Text is always live |
| Transparent pictures | Start with `vec4 c = vec4(0.0)` and use `lay()` or `solid()`, not `put()`: the edges stay clean |
| Small or detailed things | `fine=0.62` in the `BAKE` line. It also keeps small lines sharp |
| Size | 1.5 pixels for each unit. A full picture is about 0.35 MB in the game and 14 MB in the GPU |
