# Developer notes

## Tools
- Godot 4.8 (console build for headless runs, GUI build for screenshots).

## Debug aids (debug builds)
- Debug overlay: F3, or a three-finger tap on a phone.
- 6-rope stress layout: F4, or a four-finger tap.
- Playtest log: `user://playtest_log.csv`.

## Dev panel and level editor (debug builds)
Press **F1** or the small **DEV** button under the HUD. Level files are read from `res://levels/` in file-name order, so edits made while the game runs from the Godot editor are written straight into the project.
- **Play any level:** `<` `>` or type a number and Go. Reload file re-reads the JSON. Restart, speed (x0.25 to x2), Overlay and Stress are here too.
- **Solve:** replays the level's stored solution with real drags.
- **Rec:** resets the level, records the drags you make as its solution; press Stop rec, then Save.
- **Edit:** freezes the board and shows handles. Mouse: left = use the tool, right = delete what is under the cursor, Shift + left with Select = add a point to a rope. Tools: Select (drag slots, studs and rope points), Slot, Stud, Rope (click start, click end), Crossing (click a marker to flip which rope is on top). Pick the colour, each rope end's pin type and the rope type in the dropdowns. Simplify cuts a dense rope down to a few points.
- Rope lengths follow the drawn path (an elastic rope's path is its stretched route), crossings are found again after every edit, and the status line lists problems. **Test / Edit** plays the edit and goes back to editing.
- **Save** writes the loaded file, **Save as** writes a new `level_<name>.json` (the name decides where it sits in the level order), **New** starts an empty level. Saving marks the level `hand_edited` so the generator never overwrites it, and refuses a level with problems.

## Tests and tools (from the repo root)
- Perf test (6-rope stress layout, step time): `godot --headless --path new-game-project -s res://tests/perf_test.gd`
- Smoke test with every level replayed: add `-- --all-levels` to the smoke test command.
- Make a level from a recipe: `godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=N`
- Ladder levels 6-100: `godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --ladder --from=A --to=B`
- See `levels.md` for the level format and generator options.
