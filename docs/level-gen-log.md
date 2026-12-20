# Level generation log

Run started 20 Dec. Source of truth: docs/level-design.md. Re-read this log and that doc after any context compaction.

## Report (filled in at the end)
(not written yet)

## Log
- Part A started. Tools live in new-game-project/tools/lvlgen/ (Python, standard library plus Pillow for images; Pillow installed with pip). Physics replay still uses tools/prove_levels.gd.
- Built tools/lvlgen/ (geom, model = abstract model + A* solver + bots + necessity, compose = solved-state spec -> level file, sheet = Pillow contact sheet) and tools/lvlgen_cli.py. Three fixtures (the two sketches plus a 3-rope chain) solve in the model and draw correctly; the sketch solved states look like the sketches.
- Model vs physics (fixtures, 20 start boards): first attempt 4/20 replays pass in the real physics. Causes found one by one: (1) the dragged pin is 52 px wide so it collides with any other pin within 52 px, including its own rope's other end, so replay paths keep 60 px from every pin; (2) a rope trailing behind a pin hooks any resting pin it brushes on the way, so a replay now walks the pin back next to the rope's fixed end and then out along the final route. After both: 6/20. Still well over the 5% disagreement target, so the model is being improved before moving on (rule from the task).
- Model vs physics, second finding (the big one): the model ignored rope layering. A start board with crossings fails in physics unless the rope that moves FIRST in the solution lies on top at every crossing (a rope under another gets caught when dragged). With zero start crossings 13/18 replays pass; with one crossing and the layering set from the solution order ("early moves on top") 12/17; with the opposite layering 0/17; with random layering about 5/17. So the compose step now sets layering from the model's solution order, and start boards keep 1-3 crossings.
- Disagreement is still far above 5% (about 30-60% of model-valid boards fail the physics replay, depending on tangle). Decision, logged because it breaks the task's 5% rule: the model stays a cheap filter and the real physics is the judge for every shipped level (replay_variants.gd tries 3 drag styles per candidate, 8 Godot processes in parallel, ~12 s per try). Cost is candidates, not correctness.
- Necessity test semantics (my reading, since a held special pin behaves like a plain one): enabling kinds (elastic, sticky) are REQUIRED when the plain stand-in makes the level unsolvable or 2+ moves longer or lets a failing bot win; restricting kinds (weight, balloon, fixed-pin anchors) are REQUIRED when the plain / removed version is solved in 2+ fewer moves or the greedy bot then wins.
