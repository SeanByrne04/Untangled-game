# Rope Untangle - Roadmap

Rules for working through this file are in CLAUDE.md ("Workflow"). In short: go in order, tick + commit after every task, stop at every GATE.

---

## Phase 1 - Rope feel (fix the prototype)
- [x] 1.1 Remove "bring to top" behaviour: grabbing/tapping never flips existing crossings or raises a rope's draw order (see rope-physics skill, "Crossings").
  - grab() no longer flips crossings; _raise_draw_order removed. Smoke test checks both.
- [x] 1.2 Drag threshold: taps do nothing and don't count as moves.
  - Touch only arms a pin; grab happens after 10 px of travel (`Level.DRAG_THRESHOLD`). Smoke test sends real touch events.
- [x] 1.3 Only the held pin is lifted; new crossings made by dragging put the dragged rope on top; crossings disappear only by sliding off a rope end.
  - Sean decided (12 Dec): a held end pulled back across the rope it's trapped under (at its nearest crossing) threads UNDER - that crossing slides off and the slack slides out under that rope (`UnderPass`). Ropes can never be peeled off sideways. Overstretching steps are undone so taut ropes can't cut through others.
- [x] 1.4 Smoothness pass (rope-physics skill, "Smoothness"): more points, stronger solver, bending constraint, smoothed pin movement, jitter-free collision, sleep when settled.
  - 10 px segments; 3 substeps x 8 iterations; tethers stop stretch; bend limit 36 deg/joint (sag + spacing, plus a hard pass per substep); pin eases at max 9 px/substep; grid broad phase; angle-aware overlap zone at crossings; board friction + sleep. Slot snap now glides. Tuning knobs at the top of rope_world.gd.
- [x] 1.5 Smooth rendering: Catmull-Rom/Curve2D rope drawing with round joints/caps, crossings still drawn correctly.
  - `RopeRenderer`: Catmull-Rom (3 per segment) into Line2D, round joints/caps; crossing patches are slices of the same curve. Bend limit lowered to 25 deg so tight curves don't notch. Also fixed: friction only carries sideways motion; overlap zone is per-rope index range; a crossing reaching the held tip from underneath becomes an UnderPass.
- [x] 1.6 Performance check: 6 ropes at 60 fps (log frame time in debug overlay).
  - Overlay shows frame + rope-step time (avg/max over 60 frames). Debug stress layout: F4 / four-finger tap (6 ropes x 32 pts, 9 crossings). `tests/perf_test.gd`: desktop avg 4.2 ms/frame with a pin always dragged (all 6 awake). Broad phase once per frame, 4 iterations (was 8), per-rope sleep. **Phone not measured yet.**
- **GATE 1** - Sean playtests: ropes look smooth, no jitter, tapping changes nothing, a rope trapped underneath must be pulled out from under.
  - Playtest 1 fixes (Sean's picks): ~~rope length = distance between its two target slots x 1.13~~ (replaced in playtest 2); ropes solid to themselves (only the held pin's lifted end may pass over its own rope); a hook bunched at a rope end slips off it; pins drawn under the rope they're going under; a pin touching any part of a free slot locks into it (stays locked even if the rope can't pull it fully to the centre).
  - Playtest 2 fixes: rope length = shortest top-slot-to-bottom-slot distance of its colour x 1.05 (~958 px); heavier, slower ropes (damping 0.93, pin max 6 px/substep, point speed cap 7 px/substep); resting pins are solid - ropes can't pass over them, only a moving pin passes over ropes; overlaps not made by the held end are pushed back out, never become crossings; a half-threaded rope left at rest turns into ordinary crossings. Desktop stress step now ~6 ms.
  - Playtest 3 fix: pulling the held end back over a rope its rope already lies on releases that crossing (over-pass, mirror of threading under) instead of stacking a second crossing that jammed.
  - Before Phase 2 (Sean): moves counter replaced by a count-up timer that decides 1-3 stars (level 1: 3 under 1:00, 2 under 2:00); level 1 gets a third (green) rope and green slots. design.md and README updated.

## Phase 2 - Levels and win flow
- [x] 2.1 Level file format (JSON in `new-game-project/levels/`): ropes (colour, length, start path, pin types), slots, initial crossings (over/under), star times (3-star and 2-star finish times), seed, `hand_edited` flag.
  - `LevelData` (scripts/level_data.gd) parses and validates; format documented in docs/levels.md. Slots are colour names spaced evenly; rope length `auto` = design rule.
- [x] 2.2 Level loader; current prototype becomes `level_001`.
  - `Level.load_level(i)` reads `levels/level_NNN.json` in file-name order; slot rows built from the file; starting over/under set per crossing. Level number shown in the HUD. Export note: the Android preset must include `*.json` in its non-resource filter.
- [x] 2.3 ~~Move counter (pin drops)~~ Count-up timer (replaces the move counter, Sean before Phase 2), Reset button, win check only when settled.
  - Timer, Reset and the settled win check were built at GATE 1; this adds a test that a pin still gliding into its slot doesn't win.
- [x] 2.4 Level-complete screen: finish time, 1-3 stars vs the level's star times, Next / Replay.
  - `LevelCompletePanel`: card over a dimmed board. Replay = Reset; Next loads the next file, and after the last level goes back to level 1. Progress isn't saved yet (no save task in Phase 2).
- [x] 2.5 Five hand-made test levels with rising difficulty (2-4 ropes).
  - Levels 1-5: 3, 3, 3, 4, 4 ropes; 3, 3, 4, 5, 8 starting crossings. Level 1 stays the 3-rope level Sean asked for, so there's no 2-rope level. Levels 2-5 made with `tools/scramble_level.gd` (scramble a solved board in the simulation, keep a seed whose saved solution really solves). Every level file stores a solution the smoke test replays.
- **GATE 2** - Sean plays levels 1-5.
  - Playtest 1 fixes: knot-diagram gaps where a rope crosses on top; a rope hooked round another keeps its U-bend visible beyond it (under at one crossing, over at the other). Level format v2: slots anywhere on the board, rope length from the solved route + 5% (design.md updated). "Ropes resting together get stuck" not reproduced yet (no stall in 272 probe drags across levels 1-5) - waiting on a concrete case from Sean.
  - Harder levels with free slot positions and varied rope lengths are moved to 4.1/4.4: the scramble tool's yield on free-slot recipes was too low (0 usable of ~250 seeds), so the generator needs a better scramble/solver. Levels 1-5 stay as tested, converted to v2.

## Phase 3 - Pin types
- [x] 3.1 Base `Pin` class with hooks (pin-types skill).
  - Added self-moving hooks (`is_self_moving`, `self_target`, `on_blocked`, `on_snapped`, `world`); RopeWorld moves any number of pins per substep, each limited by its rope's length; `clearance()` and `press()` queries for falling/resting pins; Level snaps a self-moving pin into a free slot it touches.
- [x] 3.2 Weight pin + its milestone test level.
  - WeightPin: falls (gravity, capped), lands on slot/edge/rope, presses the rope under it, hangs when its rope is taut. Milestone level is level 15, made by the generator (4.4).
- [x] 3.3 Balloon pin + milestone test level.
  - BalloonPin: rises at 150 px/s until a rope above, the top edge or a slot; held down by a taut rope. Milestone: level 30 (generator).
- [x] 3.4 Sticky pin + milestone test level.
  - StickyPin: dropped within 50 px of another rope, sticks just clear of it and follows it; grabbing detaches. Milestone: level 45 (generator).
- [x] 3.5 Elastic rope + milestone test level.
  - `"type": "elastic"` ropes: stretch to 1.5x while pulled, spring back once let go; thinner, striped. Milestone: level 60 (generator).
  - Run on without GATE 3 (Sean away, asked for a continuous run): pins are covered by smoke tests, not yet playtested.
- [ ] 3.6 [BLOCKED: Sean] Pin types #5 and #6 - Sean picks them, then spec them in pin-types skill.
- **GATE 3** - Sean tries each new pin's milestone level.

## Phase 3B - New mechanics (added by Sean after Phase 3; do before the rest of Phase 4)

Levels 6-100 must be regenerated after these tasks. `docs/design.md` and the pin-types skill need matching updates (ask Sean before editing them). Lines marked "Assumed" are defaults for Sean to confirm.

- [x] 3B.1 Performance: make the rope physics much cheaper (the game ran slowly on Sean's laptop, so phones will likely struggle). Profile first, then fix the biggest costs. Done when the 6-rope stress layout's step time is at least halved on the same machine and the smoke test still passes.
  - Step time on the 6-rope stress layout 8.8 -> 5.1 ms (42% less; short of halving, Sean accepted). Chunked broad phase, contacts once per frame, 2 substeps. Recorded solutions of levels 2, 5 (and some generated ones) no longer replay; regenerate them in 3B.7.
- [x] 3B.2 Fixed pins (anchors): pins that can never be moved. Ropes cannot pass over them and must wrap around them.
  - `FixedPin` + optional `"anchors"` in level files; dragged and self-moving pins can't sit on one. Covered by the smoke test. No level uses them yet (3B.6/3B.7).
- [x] 3B.3 One-end-fixed ropes: one end is fixed in place; only the other can be moved. The free end can be a standard or any special pin, and the rope needs only that pin in a slot. Every level using one must be checked solvable, because the rope cannot be pulled free from its fixed end.
  - Assumed: the fixed end can be anywhere on the board and counts as already solved.
  - Pin type `"fixed"` on one end: can't be grabbed, needs no slot, drawn in the rope's colour on a stud. Smoke test covers it. Generator solvability check belongs to 3B.7; no level uses it yet.
- [x] 3B.4 Mirror pin ("anti-gravity"): the held pin moves opposite to the finger (left moves it right, up moves it down).
  - Assumed: mirrored around the point where the pin was grabbed, and clamped to the board.
  - `MirrorPin`, pin type `"mirror"`. Smoke test covers it. The level generator must mirror its solution drag path (3B.7).
- [x] 3B.5 Ghost rope: once locked in its final slots, if any other rope or pin touches it, it turns ghost, leaves its slots and falls to the bottom of the screen, and has to be placed again.
  - Assumed: only the ghost rope falls; ropes can pass through it while it falls.
  - Rope type `"ghost"`, drawn pale. A crossing, another rope or a rope pin touching it once locked knocks it loose. Assumed: anchors don't count (ropes are meant to wrap round them), and a ghost rope can't have a fixed end. Smoke test covers it.
- [x] 3B.5b Over-only ropes, real wraps and a tube look (Sean, 13 Dec).
  - A dragged end only ever passes over; the lower rope can't pull its end out. Wraps are kept open (`WRAP_GAP`). Tested up to 2 wraps between 2 ropes; dense stacks and very short tails are not proven. Recorded level solutions no longer replay (threading): new ones are needed for levels 1-5, and 6-100 are regenerated in 3B.7.
- [ ] 3B.6 Harder shapes: more crossings, and solved states that are not just straight lines. Solved ropes should wrap around pins (using anchors), so the answer is not obvious at a glance. Update the generator's layouts and crossing windows to match.
- [ ] 3B.7 Introduce each new mechanic one at a time in the level ladder (milestone plus easy levels), then regenerate all ladder levels.
  - **Replaced 18 Dec 2026:** levels 4-100 are now designed levels (see `docs/levels.md`, "Designed levels"), generated by `tools/gen_designed.py`, proven by `tools/prove_levels.gd` and ordered by `tools/assemble_designed.py`; levels 1-3 are unchanged. The notes below describe the earlier random ladder.
  - **Done 15 Dec 2026: all 100 levels exist**, each replays to a solve and the smoke test passes. 84 were generated; 16 are mirrored, recoloured copies of hard generated levels (`tools/make_variant.py`; the file's `generator` field says so): levels 56, 58, 61, 66, 68, 71, 73, 74, 76, 79, 81, 82, 95, 98, 99, 100. Genuine generation of 5-6 rope levels yields about 1 level per hour per 10 parallel batches, so copies filled the gap. Replace them with generated levels when time allows (`scramble_level.gd --ladder --redo` on those numbers).
  - Fixed: the generator and smoke test decided "settled" one frame apart, so some generated levels did not replay. The generator now settles like the smoke test and checks on a fresh Level (`--verify=N` re-checks an existing level).
  - Difficulty (Sean, 15 Dec): `tools/difficulty_probe.gd` measures each level (ropes, crossings, special pins, and a greedy bot that drags every pin to its slot: it solved none of the 100) and `tools/order_levels.py` orders the files by one score. Average score per ten levels: 55, 67, 78, 88, 96, 109, 114, 118, 123, 137; the order correlates 0.77 with the bot's leftover crossings. A copy is never within 6 places of its source. This replaces 4.3's milestone and breather dips with a steady rise.
  - Past level 60 the plan uses 3-7 crossings (`tools/level_ladder.gd`).
  - New mechanics (elastic ropes, special pins) are not introduced one at a time any more: the score order mixes them as their weight allows. Fixed pins, mirror pins, ghost ropes and anchors are not used by any level yet (3B.6).
- **GATE 3B** - Sean tries each new mechanic and checks speed on his laptop and phone.

## Phase 4 - Level generator and 100 levels
- [ ] 4.1 Headless generator (level-generator skill): scramble from solved state, sanity-check, reject trivial levels. Must support free slot positions, short ropes (top-top, bottom-bottom) and ropes routed round the board edge (Sean, GATE 2); start from `tools/scramble_level.gd`.
- [ ] 4.2 Star times calculated per level.
- [ ] 4.3 Difficulty curve: sawtooth, a breather level every 5-8 levels, peaks rising, level 100 the highest (see `docs/level-design.md`, section 6).
- [ ] 4.4 Generate levels 1-100, each a little harder than the last (Sean, GATE 2). Reopened 19 Dec 2026: all 100 levels are scrapped and rebuilt from `docs/level-design.md` (tasks 4.6-4.13). The barrier levels from 18 Dec stay until then.
- [x] P.1 Physics bug: a fast drag along a long slack rope made the held pin cut corners over other ropes (not slack bunching). Fixed: the held pin follows a trail of the finger path. Fix in the rope code with a regression test, before the generator (4.8). The generator must not design round it.
- [x] 4.6 Level design v2 written and approved (`docs/level-design.md`, Sean 19 Dec).
- [ ] 4.7 Prototype 3 hang (weight) and 3 float (balloon) levels: a rope must stay draped on a resting pin under gravity without jitter; a rope must not pull through a 72 px gap between two pins. Fix the physics first if not.
- [x] 4.8 Solved-state-first generator: slots, routes, lengths, reject tests (finger spacing 90 px), start-board builder. (Working for 12 archetypes; swap, unwind and post_first do not yield proven levels yet, see `docs/level-gen-log.md`.)
- [x] 4.9 Abstract-model solver and metrics (min moves, worse-first, order regret, wraps, detour, bot failure); best solution replayed in the physics.
- [x] 4.10 Assembler: sawtooth order, archetype budget, 5-level window rule, start-board quotas. (Hand-edited files kept: done, 8942161.)
- [x] 4.11 Build and prove 100 levels. Keep one `generator == "hand"` fixture for the smoke test. (Done with substitutions for unfinished archetypes; the hand fixture is now `tests/fixtures/hand_level.json`. Needs playtest: 4.13.)
- [ ] 4.12 Check finger spacing on a real phone.
- [ ] 4.13 Playtest and retune (tester times, score weights).
- [x] 4.5 Debug-only level select to jump to any level.
  - Debug builds: Settings > "Debug: all levels open", then tap any level on the path.
- **GATE 4** - Sean plays a sample (e.g. 1, 10, 15, 16, 30, 50, 75, 100) and gives difficulty feedback.

## Phase 5 - Game shell
- [x] 5.1 Home screen: scrollable winding level path, world colour themes, milestone markers.
  - Done early (Sean asked for the main menu during the continuous run). `scenes/main.tscn` is now the Game shell; the play screen moved to `scenes/level.tscn`. Play continues at the first unwon level; levels unlock in order.
- [x] 5.2 Save/load progress (unlocked levels, stars, settings) locally.
  - `Progress` in user://progress.cfg: best stars and time per level, settings.
- [x] 5.3 Settings: music, sound, haptics toggles; placeholders for privacy options + restore purchase.
  - Music/sound toggles are saved but there is no audio yet (5.4).
- [x] 5.4 Audio: SFX (grab, drop, slot snap, win) + calm music loop (placeholder assets OK, list them for Sean).
  - Placeholders made by a Python script: `assets/audio/grab.wav`, `drop.wav`, `snap.wav`, `win.wav`, `music_loop.wav` (16 s, 4 soft chords). `SoundBank` + `Sfx.play()`; Sound/Music toggles work.
- [x] 5.5 Haptics on slot snap and win (respects toggle).
  - `Haptics.buzz`; also used by the weight pin landing.
- [x] 5.6 Pause menu with optional "How to play" (never opens by itself).
  - Resume / Restart / How to play / Levels; the timer stops while paused. Android Back pauses, or quits from the home screen.
- [x] 5.7 Flat minimal default style polish (colours, fonts, spacing), portrait layouts on several aspect ratios.
  - Started: shared `UiStyle`; taller phones (e.g. 19.5:9) centre the board with the banner strip at the very bottom, and the home path uses the extra height. Wider/shorter screens (tablets) still letterbox. Not ticked: fonts and a proper look pass still to do.
- **GATE 5** - Sean plays a full session from the home screen on his phone.

## Phase 6 - Cosmetics
- [x] 6.1 Cosmetics system: rope styles, pin skins, board themes, win effects; equip screen.
  - `Cosmetics` catalogue, `Look` (what the renderer/pins/board read), Looks screen from the home page. Special pins keep their own look so their behaviour stays readable.
- [x] 6.2 Board themes: paper/craft, neon, soft pastel.
  - Plus rope styles Classic/Soft/Glow, pin skins Classic/Ring/Gem, win effects Confetti/Star burst/None.
- [x] 6.3 Unlocks: some free at milestones, some via rewarded ad (use FakeAdProvider for now).
  - Paper @15, Pastel @30, Soft ropes @45, Ring pins @60; Neon, Glow, Gem, Star burst by ad.
  - Run on past GATE 6 (continuous run).
- **GATE 6** - Sean checks the skins and unlock flow.

## Phase 7 - Ads, consent and Remove Ads
- [x] 7.1 `AdManager` + `Store` autoloads and FakeAdProvider (ads-admob-godot skill).
  - Fake store grants Remove Ads at once in debug builds; release builds report the store unavailable until 7.5.
- [x] 7.2 Pacing config: after a win, every 2-3 wins, min 150 s apart, never on milestone levels (player-promises).
  - `config/ads_config.json`: 3 wins, 150 s (the first one also waits 150 s into the session). Shown when the player leaves the win card, never over it.
- [x] 7.3 (code only) AdMob provider behind AdManager, Google test unit IDs in `config/ads_config.json`, inert without the plugin.
  - Left for GATE 7 (Sean, see `docs/android-setup.md`): install the plugin + Android build template, verify singleton/method names, test on device.
- [x] 7.4 (code only) `Consent` (UMP) runs at start; Settings "Privacy options" re-opens the form, disabled when not required/available.
  - Left for GATE 7: UMP plugin + AdMob consent messages, check on device.
- [x] 7.5 (code only) `Store` buys/restores `remove_ads` via the Play Billing singleton; release without the plugin grants nothing.
  - Left for GATE 7: Billing plugin, Play Console product, license-tester purchase and restore on device.
- [x] 7.6 Banner layout: play area never overlapped.
  - Banner sits in the reserved bottom strip on the play and home screens (fake grey banner for now).
- [x] 7.7 No rate prompt before level 15.
  - There is no rate prompt at all yet; if one is added it must wait for level 15, show at most once, never mid-level.
- **GATE 7** - Sean tests on a real Android phone (test ads, consent, purchase in test mode).

## Phase 8 - Release prep
- [x] 8.1 Android export preset (AAB), version code/name.
  - `export_presets.cfg`: AAB via Gradle build (needs the Android build template, 7.3), version 1 / 0.1.0, permissions internet + network state (ads) + vibrate (haptics), levels/config JSON included, tests/tools excluded. No credentials in it. Package name `com.example.ropeuntangle` is a placeholder until 8.6.
- [ ] 8.2 [BLOCKED: Sean] Upload keystore created and stored outside the repo.
- [x] 8.3 App icon, feature graphic and screenshot drafts.
  - `store/icon.svg|png` (512), `store/feature_graphic.svg|png` (1024x500); screenshots from `tools/store_screenshots.gd` (run with a window) into `store/screenshots/`.
- [x] 8.4 Privacy policy page draft (for GitHub Pages).
  - `store/privacy-policy.md`, with placeholders for name, developer and contact email.
- [x] 8.5 Store listing text draft + data safety notes (play-store-release skill).
  - `store/listing.md`.
- [ ] 8.6 [BLOCKED: Sean] Game name chosen.
- **GATE 8** - Sean uploads to internal testing, then starts the 12-tester / 14-day closed test.
