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

### The ladder (levels 1-100)
`--ladder --from=A --to=B` makes levels A..B from the plan in `tools/level_ladder.gd` (`LevelLadder.plan(n)`): rope count, fixed pins (anchors), pin and rope types and a starting-crossings window per level. Each seed lays out a **random solved board**, checks it is clean, scrambles it, and keeps it if the crossing count is in the window, it reloads the same and its solution replays. Solved shapes are not straight lines: curved and S-shaped ropes, U bends that other ropes nest inside, ropes lying 75 px apart, and ropes hooked round a fixed pin; the whole layout is flipped at random. Star times come from `LevelLadder.star_times(ropes, crossings)`. Ladder levels are saved with `"hand_edited": false`; existing files are skipped (`--redo` regenerates non-hand-edited ones). `--mod=k` keeps only levels whose number ends in k, so ten runs in parallel (`--mod=0` .. `--mod=9`) share the work evenly.

```
godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --ladder --from=1 --to=100 --mod=3
```

Rules the layouts follow:
- Rope length is the solved route plus 2%. An elastic rope's rest length is the route divided by 1.35, so its solved state is stretched to 90% of its limit (`Level.ELASTIC_FIT`).
- Solved routes keep at least 75 px apart (`ROUTE_GAP`), slots 72 px (`SLOT_GAP`). Pins start at least 80 px apart so each is easy to grab.
- A hooked rope dips round its own fixed pin; no other route may pass within 58 px of a fixed pin.

The schedule (design.md):

| Level | New |
|---|---|
| 4 | **Fixed pin** (anchor); the level after hooks every rope round one |
| 8 | 4 ropes |
| 10 | **Weight pin**; the level after uses only weights |
| 20 | **Balloon pin**, 5 ropes; the level after uses only balloons |
| 30 | **Elastic rope**; the level after is all elastic |
| 40 | **Sticky pin**; the level after is all sticky |
| 60 | 6 ropes on even levels |

Levels 6, 16, 21, 26 and so on (every fifth, skipping intro and single-type levels) have a **forced wrap**: a wall of 6-8 fixed pins 52 px apart from one side of the board, with one rope's two slots on opposite sides of it (`LevelLadder._wall`).

From level 11 on, types are mixed from a seeded pick (the newest type most often), special pins also sit on elastic ropes, and more fixed pins and special ends are added as levels go on. Mirror pins and ghost ropes exist in the game but the generator does not use them yet.
