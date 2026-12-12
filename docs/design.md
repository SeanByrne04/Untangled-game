# Rope Untangle - Design (v1, decisions locked 12 Dec 2026)

## Pitch
Untangle coloured ropes and drop their pins into matching slots. No lives, no timers, no pop-up offers, no forced tutorials.

## Core loop
1. A level shows several coloured ropes, tangled, each with a pin at both ends.
2. The player drags pins around. Ropes follow physically.
3. **Win:** every pin sits in a slot of its colour **and** no ropes cross.
4. Win screen (stars + next level). The player can never fail; a **Reset** button restarts the level instantly. No undo.

## Screen layout (portrait)
- Coloured slot rows at the top and bottom of the play area. A pin may go in **any slot of its colour, top or bottom**.
- Play area in the middle; Reset and Pause buttons in a corner.
- Banner ad strip at the very bottom, below the play area (never overlapping it).

## Rope rules
- **Fixed length.** A rope never stretches (except elastic ropes). Dragging beyond reach pulls the rope taut and drags what it's tangled with.
- **Collision.** Ropes are solid: they cannot pass through each other.
- **Layering.** Where ropes cross, one is on top. Dragging a rope that is underneath drags against the rope(s) lying on it.
- **Crossings are persistent.** Grabbing, tapping or dragging a pin never changes the over/under order of crossings that already exist. A tap with no drag changes nothing at all.
- **Held pin travels over ropes.** Only the held pin itself (not its rope) moves above other ropes. When it is dragged across another rope, that *new* crossing has the dragged rope on top.
- **Removing a crossing.** A crossing only disappears when it slides off the end of a rope - e.g. to free a rope trapped underneath, the player must pull its end back out through the crossing (under the other rope), or move the other rope's end out of the way. Because every rope has free ends, every tangle is still solvable.
- **Full control.** Any pin can be grabbed at any time (unless its type says otherwise). Bad moves can make the tangle worse.

## Stars
- 1-3 stars per level based on number of moves (pin drops) vs the level's par. Purely optional bragging rights - never required to progress, never fail the level.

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
- Default style: flat minimal (clean shapes, bold colours, white/light board) as in the original sketch.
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
- [ ] Star par values per level (set by generator from scramble length, tune in playtests).
