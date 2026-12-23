# QA report

Headless QA pass on Godot 4.8 (Windows). New tests: `new-game-project/tests/qa_test.gd` (robustness) and `tests/qa_fuzz.gd` (fuzz and timing).

```
godot --headless --path new-game-project -s res://tests/qa_test.gd
godot --headless --path new-game-project -s res://tests/qa_fuzz.gd [-- --frames=900 --every=5 --seed=1]
```

## What was tested and results

| Area | Result |
|---|---|
| Progress save/load: missing file, empty/garbage file, bad tags, wrong value types, old stars-only file, round trip, unwritable path | Pass after fix QA-2 (a bad `cosmetics/owned` value crashed loading). |
| Unlock order, `next_unplayed`, all 100 won | Pass. Winning N opens N+1; with all won, Play continues at level 100. |
| All 100 `levels/level_*.json`: parse, valid, slots on board and 72 px apart, every pin has a slot of its colour, rope paths on screen, star times ascending, stored solution present, no numbering gaps | Pass. |
| Bad level input: missing file, `{}`, one-point rope, `load_level` out of range | Pass (returns errors / false). |
| Star boundaries (60 s / 120 s edges), time formatting | Pass. |
| Timer starts on first drag, pauses with the pause menu, resumes; pause drops the held pin | Pass. |
| Reset mid-drag | Pass: held pin cleared, reset counted, positions finite. |
| Input: tap grabs nothing, release far off-board, second finger can't steal or drop the held pin, grabbing another pin while the first settles, touches ignored while paused, stray drag/release, pause mid-drag then release | Pass. |
| Level flow: level 1 solved via stored solution wins exactly once; Next goes to level 2; last level (100) solvable; Next after 100 wraps to level 1 when `loop_levels` is true, or emits `home_requested` when false (the game sets false, so it returns to the home screen); Replay clears the win | Pass. |
| Win while gliding | Pass: the win never fires while a pin is still gliding or off its slot; at win every pin sits within 2 px of its slot. |
| Existing smoke test (default subset) and perf test | Pass. Smoke test with `--all-levels` was not run here (slow; the stored solutions of levels 1, 100 and the sample were replayed by `qa_test.gd`). |
| Fuzz: random walks, 5%-per-frame teleport flicks across and off the board, random releases and resets, on 25 levels (every 5th plus levels 10/20/30/40/100), 900 frames each, plus seed 7 on 20 levels at 1500 frames | No NaN, no point outside the board margin, no crash, no step over 50 ms. One stretch glitch, see QA-1. |

## Timing (ms per world step, this machine)

| Run | avg | p95 | max |
|---|---|---|---|
| Shipped levels under fuzz | 1.1 | 2.3 | 7-9 (20 once, when something heavy overlapped) |
| 6-rope stress layout, random drags | 4.2-5.6 | 9.7-11.6 | 14-21 |
| `perf_test.gd` (scripted circular drag) | 5.2 | 8.9 | 13.2 |

ROADMAP 3B.1 recorded 5.1 ms on the stress layout; today's 5.2 ms matches (physics is being changed by other agents at the same time, so re-run after merging). p95 and max are about double the average, which on a slow phone is the number to watch.

## Bugs

| ID | Severity | Status | Description |
|---|---|---|---|
| QA-1 | Medium | **Not fixed** (physics) | A normal rope can stretch to about x1.7-2.0 of its length for roughly 0.3 s while its held pin is jammed (level 36, a normal rope held against a crossing elastic rope while the finger target keeps moving away, pin stuck while its rope's far points keep moving). It recovers on its own, but looks like a rope stretching like rubber. Repro: `qa_fuzz.gd -- --every=35 --frames=900` (seed 1) prints WARN for level 36 around frame 220-230 (and 575-590 in the other seed-1 run). The fuzz reports it as a warning, not a failure. |
| QA-2 | High (crash on start if triggered) | Fixed | `Progress.load_from` called `PackedStringArray(x)` on a non-array `cosmetics/owned` value, a script error that returned null, so the game would crash at startup with a damaged save. Now ignored if not an array. Needs a hand-edited or corrupt file to trigger. |
| QA-3 | Low | Fixed | `Game.play(index)` only checked `is_unlocked`, which is true for index 100 once level 100 is won. Reachable only if the home screen ever shows a level 101 button, in which case the old level would show with the home screen hidden. Now returns when `index >= level_count()`. |
| QA-4 | Info | Not fixed | `Progress.is_unlocked(n)` doesn't know the level count (see QA-3), so it reports level 101 as open. Harmless with the guard. |

Not a bug but worth knowing: after level 100 with `loop_levels = false` the win card says "Levels" and goes home; the home Play button then says "Play again" and starts level 100, not level 1.

## Things only a human with a phone can check

- Finger spacing and grab size (roadmap 4.12): can a thumb pick the right pin where pins and slots are 72 px apart, and does a finger cover the pin it is dragging?
- Feel: drag lag, the QA-1 rope stretch, snap and glide into slots, weight and balloon pins after the physics changes, haptics strength.
- Frame rate on a low-end phone on the stress layout (F4 / four-finger tap) and the busiest levels; the p95 of 10 ms here is the worry.
- Real multitouch (palm resting while dragging, edge swipes, the Android back gesture and the back button in each screen).
- App backgrounding mid-level (timer, held pin), screen rotation lock, notch and gesture-bar safe areas, the banner strip with a real ad.
- Ads: interstitial timing after the win card, rewarded cosmetic flow, no ads in the first levels, consent dialog, behaviour offline.
- Audio: music/sound toggles, interruptions (calls), volume.
- Fresh install and update-over-old-save on a real device, `user://progress.cfg` on Android.
