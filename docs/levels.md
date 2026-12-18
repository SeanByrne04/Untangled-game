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

### Designed levels (levels 4-100)
Levels 1-3 are the original hand-made and generated starters. Levels 4-100 are **designed**, not scrambled at random: each is built so that the board's own rules force the clever move (the player wins only by taking a rope round a fixed pin), and each is proven by replaying its solution and a list of shortcuts that must fail.

A scene is a few **barriers** (a short rope in two slots, a fixed pin touching each end) and one or two **target** ropes that have to get from a top slot to a bottom slot. The win rule forbids crossings, so a target can only pass a barrier by going round one of its fixed pins, and its length is the taut route plus about 2% (an elastic rope's rest length is the route divided by about 1.3; a drawn elastic rope's path is its stretched route). Targets start zig-zagged across the barriers, over them; with two targets they start woven, sometimes taking turns on top ("twist"). Barriers can be slanted. Pin types sit on the ends of targets; the single-type levels (weight 11, balloon 21, elastic 31, sticky 41) use that type for every pin, or for both targets' ropes when elastic.

```
python new-game-project/tools/gen_designed.py OUT_DIR COUNT SEED [weight|balloon|sticky|elastic|hard]
godot --headless --path new-game-project -s res://tools/prove_levels.gd -- --dir=OUT_DIR [--uniform]
python new-game-project/tools/assemble_designed.py LEVELS_DIR POOL_DIR::PROVER_OUTPUT ... --single weight=DIR::OUTPUT ...
```

`gen_designed.py` writes candidates with a solution, a shortcut list (`proofs.json`) and difficulty features (`meta.json`). `prove_levels.gd` keeps a candidate only if its solution solves it and none of its shortcuts do: dragging the target straight to its slot, lifting it back over the barrier and then straight down, going round all but one fixed pin, and pulling the first barrier out of the way and back. It is a check of those routes, not an exhaustive proof; `--uniform` drags every waypoint in 30 frames like the smoke test does, which is the safer way to check. `assemble_designed.py` picks candidates evenly across the difficulty score (barriers, targets, starting crossings, slant, elastic, special pins, twist, tightness), orders them by it and never uses a pin type before its first level:

| Level | New |
|---|---|
| 4 | **Fixed pin**: one pin, one rope that must go round it |
| 5-6 | A closed barrier; two ropes twisted three times |
| 10 | **Weight pin** (11 is all weights) |
| 20 | **Balloon pin** (21 is all balloons) |
| 30 | **Elastic rope** (31 is all elastic) |
| 40 | **Sticky pin** (41 is all sticky) |

Mirror pins and ghost ropes exist in the game but no designed level uses them yet. `tools/level_ladder.gd` and `scramble_level.gd --ladder` still make random levels, but the shipped levels no longer come from them.
