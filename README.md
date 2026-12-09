# X Road Racer — Godot 4.5 port

A playable port of [xroadracer](https://github.com/leibowitz/xroadracer) (a 2D
top-down racing game written in C/SDL) to Godot 4.5. The C source used for the
port is preserved in [original/](/home/gmoschini/xroadracer-task/original/) for
reference. The actual Godot project lives in this directory
([project.godot](/home/gmoschini/xroadracer-task/project.godot)).

## How to run

Requires the Godot 4.5 binary (`4.5.stable.official.876b29033`), which
the user supplied in [tools/](/home/gmoschini/xroadracer-task/tools/) (the
first upload was empty and was replaced by a valid 66 MB zip). It is also
available at the Godot website; if you run the game outside this folder,
download it there and place it on your PATH.

Then run:

```
./run.sh                            # uses tools/Godot_v4.5-stable_linux.x86_64 if present
godot --path .                      # opens the game
godot --path . --editor scenes/main.tscn   # opens the project in the editor
godot --path . scenes/editor.tscn   # opens the track editor directly
godot --main-pack export/xroadracer.pck   # runs the exported pack without the project
```

A headless simulation check (no window) is in
[tests/run_headless_test.gd](/home/gmoschini/xroadracer-task/tests/run_headless_test.gd):

```
godot --headless --path . -s tests/run_headless_test.gd
```

## What the game does

- Splash: the original `xrr_splash.png` for two seconds (press any key to skip).
- Main menu: `Single Player`, `Custom Maps`, `Quit` — the C principal menu
  only had Single Player and Quit; Custom Maps is an addition so editor maps
  are reachable (see Differences).
- Single Player map menu: the nine maps the C menu listed, then Back:
  `map1`, `heightfing`, `longroad`, `softloop`, `speedway`, `waychoice`,
  `pro1`, `road1`, `urban1`.
- Racing: the race is 10 laps. 3-2-1-GO lights, then you can drive. A car
  must cross every checkpoint stripe on the centre line in order; missing one
  sets a `missed` flag for a human player. The computer opponents are reset
  to the last checkpoint (the C behaviour) when they skip one.
- HUD: lap (`0/10` … `10/10`), lap time, speed in the same scale as the
  original (`speed * 32`), icons for laps and speed, `Pause`, finished
  standings (`#1: Player 1` …) and the AI debug overlay from F1/F2/A (see below).

## Controls

| Action | Input |
|---|---|
| Steer / accelerate / brake | Arrow keys |
| Pause | P |
| AI debug mode | A |
| AI debug per car 1 / 2 | F1 / F2 |
| HUD mode cycle | H |
| Quit race / quit menu | Esc |
| Menu up/down/confirm/back | ↑ ↓ Enter / Right ← / Esc |
| Editor move cursor | Arrow keys |
| Editor page | PgUp / PgDn |
| Editor piece | F2 (previous) / F3 (next) |
| Editor place piece | Space / Enter |
| Editor remove piece | D / Delete |
| Editor save / load | S / L |
| Editor quit | Esc |

## Port details and differences from the C original

These are intentional, and are made explicit here instead of sneaking into the
code:

- Physics and AI come from the C code exactly, not from a new re-implementation:
  acceleration `0.007`, braking `0.05`, coast `0.005833`, top speed `7.0`
  (computer cars `8.4`), turning `frameTime / 8` degrees per frame,
  movement `speed / 17` per sub-frame, up to 17 geometry steps per
  physics tick (the first `move_advanced` step plus `frameTime` sub-steps).
  They run in `_physics_process` at 60 physics frames per second, matching
  the original's average.
- Laps are `MAX_LAPS = 10` (the same as `mapInfo.maxTours` in the C code).
  The older C value `3` only lives in an unused local variable in `start.c`.
- Checkpoint logic is a faithful copy of `start.c`'s stripe sequence
  (grey 0, 8, 16, … including the `old + 9` quirk).
- Car-to-car collision uses the same Minkowski-difference / convex-hull
  separation algorithm as `calcul.c`, with a separating-axis test for the
  rounded-rectangle car shape in place of the bitmap `sge_cmcheck` test.
  Map collision (only on `map1`, `race1`, `urban1`, which have a
  `_collision.png`) is checked with lattice samples inside the car's shape,
  at the same per-substep rate.
- Car-on-edge is the original `carOnEdge` offset/reaction code.
- The AI is the original fuzzy-scan: it scans 7 directions from
  `-60°` to `+60°` across the road mask, turns to the longest (on-road) or
  shortest (off-road) stretch, coasts while turning on-road and otherwise
  accelerates.

Improvements over bugs in the original:

- Lap time was intended in the C code but the assignment was commented out,
  so it displayed as zero. The port records lap times at each line crossing
  and displays the latest one (a racing HUD would be useless without it).
- Pressing A in the C original only flipped a local variable that nothing
  read, and F1/F2 toggled sight-ray drawing onto a decoration surface that
  was never blitted to the screen. In the port, A toggles the AI debug
  mode (sight rays, `maxD` and the AI's pressed keys) and F1/F2 toggle it
  per car, which is what the README said A/F1/F2 did.
- Custom maps can be built from the C tiles in the port's race path for
  `roadagain` (its piece numbers go up to 12, but the C code only loaded
  6 tiles and read out of bounds).
- The custom menu lists every file in `assets/maps/custom` (`jungle`,
  `map1`, `map2`, `map3`, `roadagain`) like the C custom menu. Only
  `map1` and `roadagain` have the `.txt` and `_checkp` files the C
  loader requires, so only those two can be raced; selecting `jungle`,
  `map2` or `map3` shows "Cannot load map" and stays on the menu.
- Custom maps have no `_road.png` in the C data, so the AI car stayed still;
  the port builds a road mask from the composited tiles (grey = road) so
  the computer car drives.
- Saved editor maps did not get a `.txt` or `_checkp` file in the C version
  unless a piece 12 was used, which can never be selected; the editor in
  this port writes those files from the first placed piece, so saved maps
  can actually be started from Custom Maps.

No sound was added: the original has no sound engine either.

## File layout

| Item | Description |
|---|---|
| [project.godot](/home/gmoschini/xroadracer-task/project.godot) | Godot 4.5 project |
| [scenes/main.tscn](/home/gmoschini/xroadracer-task/scenes/main.tscn) | Entry (splash → menu) |
| [scenes/menu.tscn](/home/gmoschini/xroadracer-task/scenes/menu.tscn) | Main map menus |
| [scenes/race.tscn](/home/gmoschini/xroadracer-task/scenes/race.tscn) | Race scene |
| [scenes/editor.tscn](/home/gmoschini/xroadracer-task/scenes/editor.tscn) | Track editor |
| [scripts/map_data.gd](/home/gmoschini/xroadracer-task/scripts/map_data.gd) | Map loading (static + custom) |
| [scripts/race_logic.gd](/home/gmoschini/xroadracer-task/scripts/race_logic.gd) | Simulation |
| [scripts/car_physics.gd](/home/gmoschini/xroadracer-task/scripts/car_physics.gd) | Geometry / collision helper |
| [scripts/ai.gd](/home/gmoschini/xroadracer-task/scripts/ai.gd) | Computer driver |
| [scripts/race.gd](/home/gmoschini/xroadracer-task/scripts/race.gd) | Race visuals, HUD, input |
| [scripts/menu.gd](/home/gmoschini/xroadracer-task/scripts/menu.gd) | Menus |
| [scripts/main.gd](/home/gmoschini/xroadracer-task/scripts/main.gd) | Entry |
| [scripts/editor.gd](/home/gmoschini/xroadracer-task/scripts/editor.gd) | Editor logic |
| [scripts/debug_overlay.gd](/home/gmoschini/xroadracer-task/scripts/debug_overlay.gd) | AI sight-ray overlay |
| [tests/run_headless_test.gd](/home/gmoschini/xroadracer-task/tests/run_headless_test.gd) | Headless simulation test |
| [tests/playtest.gd](/home/gmoschini/xroadracer-task/tests/playtest.gd) | Interactive playthrough test (real key events) |
| [export_presets.cfg](/home/gmoschini/xroadracer-task/export_presets.cfg) | Export preset (Linux); the `include_filter` keeps the map `.txt` / `_checkp` files in the export |
| [export/xroadracer.pck](/home/gmoschini/xroadracer-task/export/xroadracer.pck) | Exported pack: `godot --main-pack export/xroadracer.pck` |
| [assets/](/home/gmoschini/xroadracer-task/assets/) | Assets from `original/data` (converted for Godot) |
| [original/](/home/gmoschini/xroadracer-task/original/) | Original C/SDL source (untouched) |

## Credits

- Original game: leibowitz's xroadracer (GPL).
- Cars, maps, splash art, and fonts come from the original project.
