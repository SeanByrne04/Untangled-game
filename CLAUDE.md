# Rope Untangle

2D rope-untangling puzzle for Android (Google Play first). Godot 4, GDScript, portrait.
Design: `docs/design.md` - read it before changing gameplay.

## Layout
- `new-game-project/` - the Godot project (`project.godot` lives here). Open this folder in Godot, not the repo root.
- `docs/` - design doc and notes.
- `.claude/skills/` - game-specific skills: `rope-physics`, `pin-types`.
- Studio-wide skills (player-promises, ads, release, level generation) come from the `studio-skills` plugin.

## Rules
- Every feature must respect the `player-promises` skill. If a request conflicts, flag it - don't build it.
- GDScript with static typing (`var x: int`, typed function signatures). One class per file, snake_case files, PascalCase `class_name`.
- Game logic (ropes, pins, win check) must not depend on ads/store code; it talks to them only through the autoloads.
- Never commit keystores, real ad IDs, or `.godot/`.

## Commands
- Run the game: open `new-game-project/` in the Godot editor and press F5.
- Headless check: `godot --headless --path new-game-project --quit` (fails on script errors).
- Smoke test (ropes, crossings, lift rule, win check): `godot --headless --path new-game-project -s res://tests/smoke_test.gd`.
- Debug overlay (debug builds): F3, or a three-finger tap on a phone.
- Make a level from a recipe (tools/scramble_level.gd, see docs/levels.md): `godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=N`. Levels 6-100 come from the ladder: `... -s res://tools/scramble_level.gd -- --ladder --from=A --to=B`.
- Perf test (6-rope stress layout, step time): `godot --headless --path new-game-project -s res://tests/perf_test.gd`. In-game stress layout (debug builds): F4, or a four-finger tap.

## Workflow - follow docs/ROADMAP.md
- Work through `docs/ROADMAP.md` **in order**, task by task, without waiting to be told to continue.
- After each task: run the headless check, tick the box (`[x]`), add a one-line note under the task if useful, and **commit** (`git commit -m "<phase>.<task>: <summary>"`).
- At a **GATE**: stop. Tell Sean exactly what to playtest and what changed, then wait for his go-ahead before starting the next phase.
- Also stop and ask (multiple-choice questions preferred) if a task is blocked, the spec is unclear, or a change would contradict `docs/design.md` or the `player-promises` skill. Never edit design.md or the skills without asking.
- Don't start tasks marked **[BLOCKED: Sean]**; skip them and continue.

## Reply style
- Use normal caveman mode for all replies to me.
- Never use caveman style in files you write: code, comments, scripts, narration, video titles/descriptions and docs stay in normal English.
