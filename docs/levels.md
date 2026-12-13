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
| `ropes[].pins` | Pin type at each end, start first: `standard`, `weight`, `balloon` or `sticky` (see the pin-types skill). |
| `ropes[].type` | Optional rope type: `normal` (default) or `elastic`. |
| `ropes[].path` | Starting shape, start pin first, in board pixels (720 x 1280 portrait). Scaled about its centre to the rope's length. |
| `crossings[]` | Starting over/under: rope `over` lies on top of rope `under` at the crossing nearest `at`. Crossings not listed default to the later rope (higher index) on top. |
| `solution[]` | Optional known solution, replayed by the smoke test to prove the level is solvable (never shown to players). Each step `{"rope": i, "end": "start"\|"end", "path": [[x, y], ...]}` drags that rope's pin through the points, then lets go (it snaps into a slot it touches). |

Rope order is also the starting draw order (later ropes drawn above earlier ones).

## Making levels
`tools/scramble_level.gd` makes a level from a recipe (each rope's colour and solved route between its two slots - the route may bend round the board - plus the wanted crossing count and star times): it lays out the solved board, drags every pin once across another rope in the simulation, saves the tangle, then reloads the file and replays the saved solution (the scramble undone). Seeds are tried in order until one gives the wanted crossings and really solves; the seed is saved in the file.

```
godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=3 --force
```

Options: `--seed=N` (first seed to try), `--tries=N`, `--verbose` (crossings after every move), `--shot=<png>` (picture of the start; run without `--headless`). It refuses to overwrite a `hand_edited` file without `--force`. Run one level at a time: two runs on the same level overwrite each other's file.
