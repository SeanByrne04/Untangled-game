# Level files

One JSON file per level in `new-game-project/levels/`, named `level_NNN.json` (`level_001.json`, `level_002.json`, ...). Levels are played in file-name order. Parsed by `scripts/level_data.gd` (`LevelData`); a file with errors is never played.

```json
{
  "version": 2,
  "id": "level_001",
  "seed": 0,
  "hand_edited": true,
  "generator": "hand",
  "difficulty": 1,
  "star_times": [60, 120],
  "slots": [
    {"color": "red", "at": [150, 180]},
    {"color": "red", "at": [420, 180]}
  ],
  "ropes": [
    {"color": "red", "length": 300.5, "pins": ["standard", "standard"],
     "path": [[170, 470], [560, 470], [560, 800], [170, 800]]}
  ],
  "crossings": [
    {"over": 0, "under": 1, "at": [400, 490]}
  ]
}
```

| Field | Meaning |
|---|---|
| `version` | Format version, currently `2` (v2: slots anywhere; v1 had top/bottom rows). |
| `id` | Level name, normally the file name without `.json`. |
| `seed` | Seed the generator used (0 for hand-made levels), so a level can be regenerated. |
| `hand_edited` | `true` = Sean made or edited it by hand. **Generators must never overwrite a level with `hand_edited: true`.** |
| `generator` | What made it (`hand`, or a generator name and version). |
| `difficulty` | Rough difficulty score for ordering (1 = easiest). |
| `star_times` | `[3-star, 2-star]` finish times in seconds. Slower than the 2-star time = 1 star. |
| `slots[]` | Each slot's colour and centre `at` (board pixels), anywhere on the board: centres inside x 50-670, y 130-1130, at least 80 px apart. Every pin needs a slot of its colour. |
| `ropes[].color` | Colour name: `red`, `blue`, `green`, `yellow`, `purple`, `orange`. |
| `ropes[].length` | Rope length in px - for authored levels, the rope's solved route between its two slots x 1.05 (design rule). `"auto"` = the two slots of its colour furthest apart x 1.05. |
| `ropes[].pins` | Pin type at each end, start first: `standard`, `weight`, `balloon`, `sticky`, `mirror` (moves opposite to the finger) or `fixed` (that end never moves and needs no slot; one end per rope; see the pin-types skill). |
| `ropes[].type` | Optional rope type: `normal` (default), `elastic` or `ghost` (knocked out of its slots and drops to the bottom if anything touches it once locked). |
| `ropes[].path` | Starting shape, start pin first, in board pixels (720 x 1280 portrait). Scaled about its centre to the rope's length. |
| `anchors[]` | Optional fixed studs `[[x, y], ...]`: they never move and ropes wrap around them. Inside the slot area, at least 80 px from any slot. |
| `crossings[]` | Starting over/under: rope `over` lies on top of rope `under` at the crossing nearest `at`. Crossings not listed default to the later rope (higher index) on top. |
| `solution[]` | Optional known solution, replayed by the smoke test to prove the level is solvable (never shown to players). Each step `{"rope": i, "end": "start"\|"end", "path": [[x, y], ...]}` drags that rope's pin through the points, then lets go (it snaps into a slot it touches). |

Rope order is also the starting draw order (later ropes drawn above earlier ones).

## Making levels
`tools/scramble_level.gd` makes a level from a recipe (each rope's colour and solved route between its two slots - the route may bend round the board - plus the wanted crossing count and star times): it lays out the solved board, drags every pin once across another rope in the simulation, saves the tangle, then reloads the file and replays the saved solution (the scramble undone). Seeds are tried in order until one gives the wanted crossings and really solves; the seed is saved in the file.

```
godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=3 --force
```

Options: `--seed=N` (first seed to try), `--tries=N`, `--verbose` (crossings after every move), `--shot=<png>` (picture of the start; run without `--headless`). It refuses to overwrite a `hand_edited` file without `--force`. Run one level at a time: two runs on the same level overwrite each other's file.

### The ladder (levels 6-100)
`--ladder --from=A --to=B` makes levels A..B from the plan in `tools/level_ladder.gd` (`LevelLadder.plan(n)`): rope count, pin and rope types, layout ideas and a starting-crossings window per level. Each seed lays out a **random solved board** (long top-to-bottom ropes, short same-side ropes, free slots anywhere, a rope routed round the board edge - as the plan allows), checks the solved board is clean, scrambles it, and keeps it if the crossing count is in the window, it reloads the same and its solution replays. Star times come from `LevelLadder.star_times(ropes, crossings)`. Ladder levels are saved with `"hand_edited": false`; existing files are skipped (`--redo` regenerates non-hand-edited ones). Different ranges can run in parallel.

```
godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --ladder --from=6 --to=20
```

The schedule (one new thing at a time, design.md / level-generator skill):

| Level | New |
|---|---|
| 6 | short ropes (two slots on the same side) |
| 8 | 4 ropes from here on |
| 11 | slots anywhere |
| 15 | **Weight pin** (milestone; then 3 easy levels) |
| 22 | 5 ropes |
| 26 | a rope routed round the board edge |
| 30 | **Balloon pin** |
| 37 | weight and balloon together |
| 45 | **Sticky pin** |
| 52 | 6 ropes |
| 60 | **Elastic rope** |
| 67 | every type mixed |
| 75, 90 | placeholders for pin types #5/#6 (plain easy levels until Sean picks them) |

Every 10th level (not a milestone) is a breather: a rope fewer and fewer crossings.
Milestone levels give the new pin two ends (or one elastic rope); the generator doesn't yet *prove* the level needs the new pin.
