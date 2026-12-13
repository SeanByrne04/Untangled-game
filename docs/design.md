# Rope Untangle - Design (v1, decisions locked 12 Dec 2026; GATE 1 and GATE 2 playtest changes 12 Dec 2026)

## Pitch
Untangle coloured ropes and drop their pins into matching slots. No lives, no countdown timers, no pop-up offers, no forced tutorials. A count-up timer only decides the optional stars; it can never fail a level.

## Core loop
1. A level shows several coloured ropes, tangled, each with a pin at both ends.
2. The player drags pins around. Ropes follow physically.
3. **Win:** every pin sits in a slot of its colour **and** no ropes cross.
4. Win screen (finish time, stars + next level). The player can never fail; a **Reset** button restarts the level instantly (and resets the timer). No undo.

## Screen layout (portrait)
- Coloured slots can be **anywhere on the board** - each level places them (top, bottom, sides, middle). A pin may go in **any slot of its colour**. A rope's two target slots can be far apart (top to bottom) or close together (two top slots, two bottom slots).
- Play area in the middle; Reset and Pause buttons in a corner. The count-up timer (m:ss) sits top-left.
- Banner ad strip at the very bottom, below the play area (never overlapping it).

## Rope rules
- **Fixed length.** A rope never stretches (except elastic ropes). Dragging beyond reach pulls the rope taut and drags what it's tangled with.
- **Rope length.** Set by the level's solved end state: the length of the route the rope takes between its two slots when solved (which may bend, e.g. round the edge of the board) plus 5% slack. Without an authored route, it is the distance between the two slots of its colour furthest apart, plus 5%. So ropes vary: short ropes between neighbouring slots, long ones that run round the board.
- **Weight.** Ropes feel heavy and move a little slowly: they don't whip, and fast drags never push a rope through another rope or a pin.
- **Collision.** Ropes are solid: they cannot pass through each other, or through themselves (a rope can't loop through or over itself). Only the end of a rope being dragged may pass over its own rope while held.
- **Pins block ropes.** A resting pin is solid: a rope cannot pass over it and gets caught around it, so the pin has to be dragged out of the way. Only a pin being dragged passes over ropes.
- **Layering.** Where ropes cross, one is on top. Dragging a rope that is underneath drags against the rope(s) lying on it.
- **Seeing over/under.** The rope on top casts a soft shadow on the rope underneath.
- **Hooks.** A rope that loops round another (under it, then back over it) keeps its U-bend visible beyond the other rope: under at one crossing, over at the other, with the bend showing on the far side - never folded up hidden under (or on top of) the other rope.
- **Crossings are persistent.** Grabbing, tapping or dragging a pin never changes the over/under order of crossings that already exist. A tap with no drag changes nothing at all.
- **Held pin travels over ropes.** Only the held pin itself (not its rope) moves above other ropes. When it is dragged across another rope, that *new* crossing has the dragged rope on top.
- **Over only (13 Dec 2026).** A dragged end always passes above other ropes, never underneath. A rope lying underneath cannot be pulled out from below: the player reverses the move, or moves the rope on top.
- **Twists.** Dragging the lower rope's end back across the upper rope takes it over the top, so the two ropes wrap round each other. Wraps stay in the physics, can stack, and each must be unwound.
- **Removing a crossing.** A crossing only disappears when it slides off the end of a rope, and because pins block ropes that only happens while a pin is being dragged. The end of the lower rope can never be drawn out from under it. Every tangle stays solvable by undoing moves.
  - **Pull back over.** A rope lying on top of another is freed by dragging its end back over that rope; the slack slides off over the top.
  - Dragging an end across a rope makes a new crossing with the dragged rope on top.
- **Full control.** Any pin can be grabbed at any time (unless its type says otherwise). Bad moves can make the tangle worse.

## Timer & stars
- A count-up timer starts on the player's first real drag (not on a tap) and stops when the level is solved. It never fails or limits a level, and Reset sets it back to 0:00.
- 1-3 stars per level from the finish time vs the level's two star times: at or under the first = 3 stars, at or under the second = 2 stars, otherwise 1. Every win earns at least 1 star. Purely optional bragging rights - never required to progress.
- There is no move counter.
- Level 1: 3 stars under 1:00, 2 stars under 2:00 (to tune in playtests).
- Levels get a little harder every level: more ropes, more crossings, and more varied slot positions and rope lengths.

## Level 1
- Three ropes: red, blue and green. Red is a U with blue zig-zagging through it (red on top at one crossing, blue at the other); green zig-zags down the right side with its end lying over red's U. Three crossings at the start.
- Slots in a top and bottom row, left to right - top: blue, red, green, red; bottom: blue, blue, red, green. Solved, the ropes run side by side: blue, red, green. (Later levels place slots freely.)

## Pins
| Pin | Behaviour | Unlocks at |
|---|---|---|
| Standard | Drag and drop anywhere. | Level 1 |
| Weight | When released, falls until it lands on a rope, slot or floor, dragging its rope down. | Level 15 |
| Balloon | When released, floats upward until stopped. | Level 30 |
| Sticky | When released, snaps to the nearest rope and follows it. | Level 45 |
| Elastic rope | Stretches under tension (rest length), springs back. | Level 60 |
| TBD #5 | Pick before launch (candidates: portal, linked, paint, magnet, turntable). | Level 75 |
| TBD #6 | Pick before launch. | Level 90 |

Unlock order is a draft - reorder after playtesting. Full specs: `.claude/skills/pin-types/SKILL.md`.

## Progression
- **100 levels at launch.** Milestone every 15 levels unlocks a new pin type.
- The milestone level can only be solved using the new pin - that is the tutorial. Followed by 2-3 easy levels with it.
- Scrollable winding level path on the home screen; colour theme changes per world (between milestones).

## Look & feel
- Default style: clean, bold colours on a white/light board; ropes are rounded, shaded tubes with a dark outline and soft shadows where they cross, so wraps read clearly (13 Dec 2026).
- Alternative styles as cosmetic skins: paper/craft, neon glow, soft pastel.
- Audio: sound effects + calm background music.
- Haptics: on pin snapping into a slot and on level win.
- Settings: music toggle, sound toggle, haptics toggle, privacy options (ad consent), restore purchase.

## Cosmetics
- Rope styles, pin skins, board themes (paper / neon / pastel), win effects.
- Unlocked by a mix of progress (some free at milestones) and rewarded ads (opt-in, cosmetic only).

## Monetisation (see studio `player-promises` skill)
- Banner at the bottom.
- Interstitial only after a win, every 2-3 wins, min 150 s apart, never on a milestone level.
- Rewarded ads unlock cosmetics only.
- Remove Ads: EUR 1.99 (removes banner + interstitials; restorable).
- No rate prompt before level 15.

## Platform & tech
- Godot 4.8, GDScript, Mobile renderer, portrait. Project folder: `new-game-project/`.
- Android / Google Play first; iOS maybe later.
- No analytics at launch. Playtest data (moves, time) logged locally in debug builds only.

## Name
Working title "rope-untangle"; real name decided before the store listing.

## Still open
- [ ] Pin types #5 and #6.
- [ ] Star times per level (set by generator from scramble length, tune in playtests).
