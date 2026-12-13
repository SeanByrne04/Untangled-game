# Rope Untangle

A 2D rope-untangling puzzle for Android (Google Play first), built in Godot 4.8 with GDScript, portrait.

Drag the pins at the ends of coloured ropes to untangle them, then drop every pin into a slot of its own colour. A level is solved when every pin sits in a matching slot and no ropes cross.

## How it plays
- **Ropes** have a fixed length: just long enough to reach from a top slot to a bottom slot of their colour, plus a little slack. They feel heavy, move a little slowly, and never stretch.
- **Ropes are solid** to each other and to themselves. Fast drags can't push a rope through another rope or a pin.
- **Pins block ropes.** A rope can't slide over a resting pin; you have to drag the pin out of the way. Only a pin you're dragging passes over ropes.
- **Crossings never flip.** Grabbing or tapping a pin changes nothing. A crossing only goes away when it slides off a rope's end:
  - pull a trapped rope's end back out **under** the rope lying on it, or
  - pull a rope's end back **over** a rope it lies on.
- **Timer and stars.** A timer counts up from your first drag and stops when you win. Your time sets 1-3 stars; every win earns at least one. There are no move limits, no countdowns, no lives and no way to fail - Reset restarts instantly.
- **Levels** live in `new-game-project/levels/` as JSON files (format: [docs/levels.md](docs/levels.md)). Five so far, getting harder: 3 ropes up to 4 ropes, 3 up to 8 crossings. Level 1 has three ropes (red, blue, green) and three crossings.
- **Winning** shows your time and stars, with Replay and Next.

Full design: [docs/design.md](docs/design.md). Build plan: [docs/ROADMAP.md](docs/ROADMAP.md). Rules for working on the project: [CLAUDE.md](CLAUDE.md).

## Running it
- Open the `new-game-project/` folder in the Godot 4.8 editor and press F5.
- Headless check: `godot --headless --path new-game-project --quit`
- Smoke test: `godot --headless --path new-game-project -s res://tests/smoke_test.gd`
- Perf test: `godot --headless --path new-game-project -s res://tests/perf_test.gd`
- Make a level: `godot --headless --path new-game-project -s res://tools/scramble_level.gd -- --level=N`, or the ladder for levels 6-100: `-- --ladder --from=A --to=B` (see docs/levels.md)
- Debug builds: F3 (or a three-finger tap) toggles the debug overlay; F4 (or a four-finger tap) loads a 6-rope stress layout.
