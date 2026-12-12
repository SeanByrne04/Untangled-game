# Level files

One JSON file per level in `new-game-project/levels/`, named `level_NNN.json` (`level_001.json`, `level_002.json`, ...). Levels are played in file-name order. Parsed by `scripts/level_data.gd` (`LevelData`); a file with errors is never played.

```json
{
  "version": 1,
  "id": "level_001",
  "seed": 0,
  "hand_edited": true,
  "generator": "hand",
  "difficulty": 1,
  "star_times": [60, 120],
  "slots": {
    "top":    ["blue", "red", "green", "red"],
    "bottom": ["blue", "blue", "red", "green"]
  },
  "ropes": [
    {"color": "red", "length": "auto", "pins": ["standard", "standard"],
     "path": [[170, 470], [560, 470], [560, 800], [170, 800]]}
  ],
  "crossings": [
    {"over": 0, "under": 1, "at": [400, 490]}
  ]
}
```

| Field | Meaning |
|---|---|
| `version` | Format version, currently `1`. |
| `id` | Level name, normally the file name without `.json`. |
| `seed` | Seed the generator used (0 for hand-made levels), so a level can be regenerated. |
| `hand_edited` | `true` = Sean made or edited it by hand. **Generators must never overwrite a level with `hand_edited: true`.** |
| `generator` | What made it (`hand`, or a generator name and version). |
| `difficulty` | Rough difficulty score for ordering (1 = easiest). |
| `star_times` | `[3-star, 2-star]` finish times in seconds. Slower than the 2-star time = 1 star. |
| `slots.top` / `slots.bottom` | Slot colours left to right. Slots are spaced evenly across the board. Every pin needs a slot of its colour. |
| `ropes[].color` | Colour name: `red`, `blue`, `green`, `yellow`, `purple`, `orange`. |
| `ropes[].length` | Rope length in px, or `"auto"` = shortest top-slot-to-bottom-slot distance for its colour x 1.05 (design rule). |
| `ropes[].pins` | Pin type at each end, start first: currently only `standard`. |
| `ropes[].path` | Starting shape, start pin first, in board pixels (720 x 1280 portrait). Scaled about its centre to the rope's length. |
| `crossings[]` | Starting over/under: rope `over` lies on top of rope `under` at the crossing nearest `at`. Crossings not listed default to the later rope (higher index) on top. |
| `solution[]` | Optional known solution, replayed by the smoke test to prove the level is solvable (never shown to players). Each step `{"rope": i, "end": "start"\|"end", "path": [[x, y], ...]}` drags that rope's pin through the points, then lets go (it snaps into a slot it touches). |

Rope order is also the starting draw order (later ropes drawn above earlier ones).

## Making levels
`tools/scramble_level.gd` makes a level from a recipe (colours, scramble moves, wanted crossing count, star times): it lays out the untangled board, drags pins over other ropes in the simulation, saves the tangle, then reloads the file and replays the saved solution (the scramble undone). Seeds are tried in order until one gives the wanted crossings and really solves; the seed is saved in the file.

```
godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=3 --force
```

Options: `--seed=N` (first seed to try), `--tries=N`, `--verbose` (crossings after every move), `--shot=<png>` (picture of the start; run without `--headless`). It refuses to overwrite a `hand_edited` file without `--force`. Run one level at a time: two runs on the same level overwrite each other's file.
