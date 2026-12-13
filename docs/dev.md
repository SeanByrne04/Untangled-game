# Developer notes

## Tools
- Godot 4.8 (console build for headless runs, GUI build for screenshots).

## Debug aids (debug builds)
- Debug overlay: F3, or a three-finger tap on a phone.
- 6-rope stress layout: F4, or a four-finger tap.
- Playtest log: `user://playtest_log.csv`.

## Tests and tools (from the repo root)
- Perf test (6-rope stress layout, step time): `godot --headless --path new-game-project -s res://tests/perf_test.gd`
- Smoke test with every level replayed: add `-- --all-levels` to the smoke test command.
- Make a level from a recipe: `godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=N`
- Ladder levels 6-100: `godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --ladder --from=A --to=B`
- See `levels.md` for the level format and generator options.
