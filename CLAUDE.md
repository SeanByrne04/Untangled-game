# Rope Untangle

2D rope-untangling puzzle for Android (Google Play first). Godot 4, GDScript, portrait.
Read `docs/design.md` before changing gameplay.

## Folders
- `new-game-project/` - Godot project root (open this, not the repo root). `scripts/`, `scenes/`, `levels/` (JSON), `tests/`, `tools/`.
- `docs/` - `design.md`, `ROADMAP.md`, `levels.md` (level format, generator, ladder), `dev.md` (debug keys, perf, tooling).
- `.claude/skills/` - `rope-physics`, `pin-types`.

## Conventions
- Static typing everywhere. One class per file, snake_case file, PascalCase `class_name`.
- Game logic never depends on ads/store code; only via the `AdManager`/`Store` autoloads.
- Respect the `player-promises` skill; flag conflicts instead of building them.
- Never commit keystores, real ad IDs, or `.godot/`. Never edit design.md or skills without asking.

## Run and test (from repo root)
- Play: open `new-game-project/` in Godot, F5.
- Script check: `godot --headless --path new-game-project --quit`
- Smoke test: `godot --headless --path new-game-project -s res://tests/smoke_test.gd`

## Workflow
Follow `docs/ROADMAP.md` in order. After each task: script check, tick `[x]`, commit `<phase>.<task>: <summary>`. Stop at each GATE with playtest notes for Sean. Ask (multiple choice) when blocked or unclear. Skip `[BLOCKED: Sean]`.

## Reply style
- Use normal caveman mode for all replies to me.
- Never use caveman style in files you write: code, comments, scripts, narration, video titles/descriptions and docs stay in normal English.
