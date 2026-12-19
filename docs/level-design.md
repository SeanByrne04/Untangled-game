# Level design v2 (PLAN, not yet approved)

Status: draft for Sean. Nothing here is built. It replaces the "forced fixed pin / one solution" principle in `docs/design.md` and the barrier template in `tools/gen_designed.py`. All 100 current levels are to be scrapped. The tools stay: prover, smoke test, editor, assembler (see section 8 for what each needs).

Reading of the sketches (both are solved boards):
- Sketch 1: red hooks tightly round the top pin of the straight green rope and comes back down; yellow runs the long way round the left edge and the bottom to its far slot. Blue is a plain short rope.
- Sketch 2: green runs along the top, round the outside of red's right pin and down the right edge; yellow bends round blue's left pin; purple is a free curve at the left.
- So: ropes bend round other ropes' end pins, some ropes take the long way round, and nothing lies on or under anything else. This is what sections 1 and 4 build.

Revision 2 (Sean's feedback applied): mirror and ghost moved to "Future update" (section 11), weight and balloon role redone (4B), sawtooth difficulty, finger spacing, bots on the abstract model, decisions recorded (section 9).

## 1. The core idea

**Ropes are the walls.** In a solved board no rope lies over or under another. A resting pin is solid and a rope cannot cross another rope. So every rope's solved shape is the shortest path that stays clear of every other rope, every pin in a slot and every fixed pin. When a rope's two slots sit on opposite sides of another rope, the rope has to go round that rope's end pin. This costs no special rule: it is how the physics already works.

**Tight lengths make the detour compulsory.** A rope's length is its solved route times 1.02. It cannot reach its slot in a straight line (that line is blocked), and it is too short to go round the other end of the obstacle. The player has to find the one side that is long enough.

**Non-obvious, not unique.** A level may have several solutions. It must pass this test: the obvious plan (drag each pin straight to its nearest slot of its own colour) fails, and the way out can be found by thinking, not by luck.

**While held, a pin behaves normally** (except mirror). So a special pin can only force something through what happens after it is released, or through where it can be placed. Section 4 is built on that.

## 2. Designing a level: solved state first

1. **Slots.** Place all slots, anywhere on the board. A colour may have more slots than pins (decoys).
2. **Roles.** Choose which rope is the wall, which ropes wrap it, and the order they would be built in.
3. **Routes.** For each rope, compute the shortest centre-line path between its two chosen slots that avoids:
   - other solved ropes (centre-line clearance at least 26 px, rope thickness is 20),
   - every other pin in a slot, and every fixed pin (clearance 36 px: pin radius 26 plus half the rope thickness 10),
   - the board edge.
4. **Length.** Length = route x 1.02. Elastic: rest length = route / 1.35 (as now). The route is the rope's tight shape; there is no spare rope.
5. **Reject tests (all must hold):**
   - **Blocked direct:** the straight line between the rope's two slots is crossed by another solved rope or pin, or the route is at least 1.25 times the straight distance (at least one "core" rope per level).
   - **No long way:** the next-best route (round the other side of the obstacle) is longer than the rope. Otherwise the level has a hidden easy solution. (Exception: archetype Long Way, where the long route is the intended one and the short one is blocked.)
   - **Clean solved state:** zero crossings, zero under-passes, all pins seated.
   - **Finger spacing:** see section 3 (pins of different ropes at least 90 px apart in every start board).
   - **Decoy check:** if the level claims decoy slots, a rope placed in the decoy pairing must fail (too short, or blocked).
6. **Start board** (section 3), then **solve it** with the tools (section 8) and measure the metrics (section 5).

## 3. Starting board rules

- **Normal start (at least 80% of levels):** every rope end starts at least 100 px from every slot (snap radius is 70). The ropes lie in a believable tangle with crossings that the player can resolve.
- **One end already in its correct slot:** at most 5% of levels (5 of 100). Only to teach "that one is done, leave it" or as a tiny early level.
- **One end in the WRONG colour's slot (a squatter):** at most 15% of levels (15 of 100). Only when it is part of the puzzle: the squatter blocks a corridor, or shows how a rope can be parked.
- No level starts solved. No level starts with a rope on top of itself.
- **Tangle quality.** Crossings are there to be worked through, not for noise. A start with a crossing no solution needs is allowed (a red herring) but never more than a third of all crossings.
- **Finger spacing.** The viewport is 720 px wide, about 11 px per mm on a typical 6-inch phone, so a pin (52 px across) is under 5 mm and a fingertip covers about 9 mm. In every start board, and in every parking spot a solution uses, pins of different ropes are at least 90 px (about 8 mm) apart centre to centre, so the right pin can be grabbed. Seated pins keep the existing 72 px slot gap (`SLOT_GAP`). The check is a reject test in the generator and is confirmed once on a real phone (build a screenshot at phone resolution and try grabbing the closest pair).
- **Reachability.** The start board must be one the player can reach by moves in the game, and a replayed solution must win in the real physics (the smoke test). Slack that bunches in a rope and never slides off a pin is a physics bug, not a rule: it gets fixed in the rope code (roadmap task P.1), and the generator does not design round it.

## 4. Archetypes

Each archetype is the "aha" plus a recipe for the solved state. "Wall" is the rope that others go round, "post" is the pin of the wall that is wrapped.

**Core (wrap-based):** Hook, Chain, Long Way, Nest, Lasso, and the weight and balloon "Hang" archetypes of 4B. **Support (used to vary or sharpen the core):** Decoy Slots, Squatter, Swap, Post First, Unwind, Screw Corner. Support archetypes together are under half of the 100 levels.

### A1. Hook
- **Aha:** the green end cannot go straight down: the red rope's pin is in the way, and green is only long enough to go round it.
- **Solved state:** a short wall rope (red) sits in its two slots. Green's two slots sit on opposite sides of red's end pin, near it. Green's route hugs the pin on the side nearer the wall end. Length is just enough for that side.
- **Uses:** 2 ropes, standard pins. 3 or more ropes for later versions (two hooks on one wall).

### A2. Chain
- **Aha:** red must be seated first so green can wrap its pin, and green must be seated before blue can wrap green's pin.
- **Solved state:** A wraps B's pin, B wraps C's pin, C wraps D's pin. 3 to 5 ropes. Each rope's route avoids the next rope's body entirely.
- **Uses:** order dependence. Seat them in the wrong order and an earlier rope lies across a later pin's slot.

### A3. Long Way
- **Aha:** the slots look close, but a wall of ropes blocks the short way, so the rope goes the long way round.
- **Solved state:** two or three ropes (or a rope plus the board edge) form a wall. The wrapping rope's slots sit one on each side, and its route runs round the far end of the wall. The near end is closed: it is too close to the edge for the rope to pass (gap under 26 px) or another rope's pin closes it.
- **Uses:** long ropes, a clear difference between straight distance and the real route.

### A4. Post First (support, about 4 levels)
- **Aha:** the pin I need for a post is buried in the tangle, so untangle that rope first.
- **Solved state:** as Hook, but at the start the wall rope's pin is under or tangled in the wrapping rope. The player must free and seat the wall before the wrap can work.
- **Uses:** pull-back and unwind moves (over-only physics). Metric: high order dependence.

### A5. Decoy Slots (support)
- **Introduction:** a colour having more slots than pins is taught first in an easy level (level 3): one colour has three slots and any two work, so the player learns that a pin may go in any slot of its colour. Real decoys (where only one pairing works) start at level 8.
- **Aha:** the nearer slot of my colour is a trap; the rope is too short for the other end to reach a good pair.
- **Solved state:** a colour has three or four slots for two pins. Only one pairing gives the rope a legal route within its length. The tempting pairing looks shorter but forces a route longer than the rope, or a crossing.
- **Uses:** extra slots per colour, plus any wrap or wall.

### A6. Squatter
- **Aha:** the pin that looks "done" is in the wrong slot and must leave first; it also blocks the corridor.
- **Solved state:** as Hook or Chain, but at the start one rope end sits in another colour's slot (or, rarely, its own slot) on the path where another rope must pass. The rope must be moved out ("worse first": it unseats a pin) before others can pass, then seated last.
- **Quota:** the squatter start rule (at most 15% of all levels). This archetype is up to 7 of them.

### A7. Swap
- **Aha:** two ropes must trade places, and there is no way to do it without parking one end somewhere neutral first.
- **Solved state:** red slots and blue slots are exchanged compared to where the ropes start; the final shapes do not cross. Every direct swap crosses.
- **Uses:** parking spots (a neutral place on the board to leave a pin while the other rope passes).

### A8. Unwind (support, about 5 levels)
- **Aha:** the ropes are wrapped round each other; the top one must be freed first, then the lower one, in that order.
- **Solved state:** an easy solved state (often two parallel ropes). The challenge is the start: 2 to 3 twists that must be undone in the right order (over-only physics: pull a top rope's end back over).
- **Uses:** the existing twist and wrap physics. Use a sensible limit: at most 2 wraps between two ropes (tested limit).

### A9. Nest
- **Aha:** build from the inside out. The inner U is seated before the outer U can wrap it.
- **Solved state:** concentric or nested bends: the outer rope runs round the inner rope's pins; each is longer than the last.
- **Uses:** 3 ropes. Good for elastic ropes (the outer one is stretched round).

### A10. Lasso
- **Aha:** the rope must go round two pins together; going between them is too tight.
- **Solved state:** two pins of different ropes sit close, 72 to 90 px apart (the slot gap is 72, so never closer). The route rule needs 98 px between two pins before a rope counts as able to pass between them (36 px each side plus 26 px of margin), so the wrapping rope's route goes round the pair. To be checked once in the physics that a rope really cannot be pulled through a 72 px gap.
- **Uses:** pins placed deliberately close. Respects the finger spacing rule (90 px) at the start; the pair is only that close once seated.

### A11. Screw Corner (rare)
- **Aha:** a fixed screw is the corner of a long rope's route.
- **Solved state:** one fixed pin (rarely two) bends a long route that would otherwise cut across a wall. Never a row of pins and never the only blocker in the level.
- **Quota:** at most 5 of 100 levels. Fixed pins are an optional extra, not a template.

### Mixed finale
Late levels combine two or three archetypes on one board (for example Chain plus Decoy Slots plus a squatter). They are not an archetype; they count in section 7 as "finale".

## 4B. A puzzle role for every special type (first 100 levels)

Held pins act normally, so a special type earns its place through what happens after release, or through tension. Mirror and ghost are not in the first 100 levels (section 11).

### Weight: "Hang" (core)
**Rule used:** a released weight end falls until it reaches its slot, a rope below it, the bottom edge, or until its own rope goes taut. A rope caught on a resting pin cannot slide over it, so the rope hangs from that pin like a coat on a nail. Gravity, not the player, decides the final shape of the rope.

**How a level forces it:** the weight's slot is placed where the weight comes to rest when the rope hangs from one particular pin (the "nail"), and the rope is only as long as that hang. Hanging it from any other pin leaves the weight too high, too far to one side, or the rope too short to reach.

1. **Coat on a Nail (2 ropes).** A's weight end must hang over the end pin of B. Aha: B's pin has to be seated first (a nail must be on the wall before a coat goes on it), and the weight is released on the far side of the pin so the fall drags the rope over it. The slot sits where the weight comes to rest.
2. **Which Nail (3 to 4 ropes).** Several pins could hold the coat. Only one gives a hang whose weight ends in its slot. The others look just as good (at least one decoy nail that is near and at the right height). Order matters too: a nail that already holds a coat must not be moved, so the ropes seat in a set order (the hung rope's nail first, then the rope hanging from it, and so on). Hanging a coat on a coat is allowed (a chain of hangs).

**Loose ropes:** a weight rope may have up to about 10% extra length so it hangs in a visible sag, only where a hang needs it, in at most 5 levels in the whole game. The level file marks it (`"loose": true`), the generator never makes other ropes loose, and the rejection tests use the real length.

**Needs a prototype first (3 levels):** that a rope really stays draped on a resting pin under gravity without jitter or sliding off. If it does not, fix the physics first (see P.1 in the roadmap).

### Balloon: "Float" (core)
**Rule used:** the mirror of weight. A released balloon end rises until its slot, a rope above it, the top edge, or until its rope goes taut. A rope caught below a resting pin cannot pass it, so a balloon rope floats up and is caught under the pin, bent round it from beneath. The floating rope's shape is decided by which pin it is caught under.

**How a level forces it:** the balloon's slot is where the balloon rests when its rope is caught under one particular pin, and the rope is only as long as that route.

1. **Caught Under (2 ropes).** A's balloon end is released below B's pin. It rises, A's rope lodges under B's pin and the balloon settles in its slot beside it. Aha: release it on the correct side and below the pin, and make sure nothing else is above that point.
2. **Float Order (3 to 4 ropes).** More than one pin is above the release point. A balloon is caught by the first pin it meets going up, so the player has to arrange for the intended pin to be the first (move or delay the seating of a decoy pin that sits in the way, and seat it afterwards). Order is the puzzle. Loose rope rule as for weights.

**Weight and balloon on one rope** (used in later levels and the finale): the weight hangs from a nail on one side and the balloon is caught under a pin on the other, and they settle when the rope has no slack. The slots are placed to the settled positions.

### Elastic rope (rest length = route / 1.35, stretches to 1.5x)
- **Tension is the clue.** The solved rope is at about 90% of its limit.
  - **Stretch round (Nest or Hook):** the outer rope is elastic and just long enough; the wrong side would need more than 1.5x. The visible stretch shows which side works.
  - **Recoil unwind (Unwind):** releasing a stretched end makes the rope spring back and pull what it is caught on, so a wrap can be undone by releasing at the right spot.
  - **Seat the far end first:** a stretched end let go anywhere but a slot snaps back.

### Sticky (attaches to the nearest other rope when released; a slot wins over a rope)
This is the existing spec in `pin-types` (nearest point on another rope within the radius, follows it, grab to detach). Decision 3: if a slot and a rope are both in range, the slot wins. Tests: see section 9.
- **Movable post:** stick a pin onto a seated rope and it becomes a free-standing post, so another rope can wrap it where there is no fixed pin.
- **Tow:** drag rope B and the sticky end attached to it goes along.
- **Hazard:** released too near the wrong rope it glues itself on; this is the decoy.
- **Unsolvable without it:** a wrap that needs a post in the middle of the board.

## 5. Difficulty metrics

The solver (section 8) measures most of these. Rope and crossing counts are inputs only and are not in the score.

| Metric | Meaning | Source |
|---|---|---|
| **M** extra moves | Minimum drags to win, minus the number of pins to seat. | solver |
| **W** worse-first moves | Moves in a shortest solution that raise the crossing count or unseat a pin. | solver |
| **O** order regret | Of the obvious first moves (drag a pin to its nearest own slot), the fraction that leave the board further from solved, 0 to 1. | solver |
| **R** wraps | Ropes whose solved route is bent round a pin or rope with at most 3% spare length. | solved state |
| **D** detour | Largest route / straight-distance ratio (and the mean). | solved state |
| **G** bot failure | Share of 200 random-order runs and 1 greedy run that fail. Run on the abstract model; only the best solution is replayed in the real physics. | solver |
| **X** decoys | Tempting wrong choices (slot pairing, side of an obstacle, nail). **Declared** by the designer in the level file and checked by the reject tests; not measured. | declared |
| **T** tester time | Human first-play time, entered after a playtest. **Manual.** Used only to retune the weights. | manual |

First formula, to be tuned against playtests:

```
score = 3*M + 10*W + 20*O + 8*R + 15*(Dmax - 1) + 5*X + 15*G
```

A level is accepted only when the greedy bot fails and `M` is at least 1 (never a pure drag-to-slot level, except levels 1 and 2).

## 6. Variety and teaching rules

- **No archetype in more than 15% of levels** (at most 15 of 100); the budget in section 7 keeps every archetype at 11% or less.
- **No repeated slot layout** anywhere in the 100.
- **No repeat of the same (archetype, rope count, special type) within any 5-level window.** This also means the same archetype never comes twice in a row.
- **Teach in four beats for each mechanic:** introduce (alone, on a breather level), test (a short level on a different archetype), twist (a corner such as a squatter, loose rope or decoy nail), combine (with earlier mechanics). The single-type level comes two levels after the introduction.
- **Sawtooth difficulty.** Scores climb over a run of 4 to 7 levels, then a **breather** follows (every 5 to 8 levels: levels 6, 12, 18, 24, 30, 36, 42, 49, 55, 62, 68, 75, 82, 88, 94). A breather scores about 60 to 75% of the peak before it. It is still a real wrap puzzle, never a plain tangle. New mechanics are introduced on breathers. The peaks rise across the game and level 100 is the highest.
- **Start board rules** from section 3 apply: at most 5% pre-seated, at most 15% wrong-slot, otherwise every end at least 100 px from every slot, and pins of different ropes at least 90 px apart.
- **Fixed pins** only as Screw Corner: at most 5 levels, never a row of three or more.

## 7. Proposed 100-level curriculum

Levels 1 to 3 of today are scrapped too (decision 4). Introductions: weight 12, screw 18, balloon 24, elastic 36, sticky 49. Each is on a breather level, followed by a test level, a single-type level two after it, and a twist four to five after it. Extra slots per colour appear first at level 3 in an easy form.

| Levels | Archetypes | Introduces | Notes |
|---|---|---|---|
| 1-2 | Plain tight tangle, no wrap | drag, slots, over/under | At most one pre-seated end here. |
| 3 | Easy Decoy Slots (a colour with 3 slots, any pair works) | extra slots per colour | |
| 4-6 | Hook (first wraps), breather at 6 | wrapping another rope's pin | Two ropes. |
| 7-11 | Hook, Long Way (9), Decoy with a real trap (8), Post First (10) | | Two to three ropes. |
| 12 | Breather: Coat on a Nail | **Weight** | Test 13, single-type 14, twist 16 (Which Nail). |
| 13-17 | Coat on a Nail, Which Nail, Hook, Long Way, Unwind (15) | | First 3-rope Chain at 17. |
| 18 | Breather: Screw Corner | **Fixed pin** (optional extra) | |
| 19-23 | Chain, Nest, Which Nail, Lasso (22), Decoy | | |
| 24 | Breather: Caught Under | **Balloon** | Test 25, single-type 26, twist 28 (Float Order). |
| 25-29 | Caught Under, Float Order, Chain, Squatter (28) | | |
| 30 | Breather | | |
| 31-35 | Nest, Lasso, Swap (33), Long Way, weight + balloon on one rope (35) | | |
| 36 | Breather: Hook with an elastic rope | **Elastic** | Single-type 38, twist 41. |
| 37-41 | Elastic Nest, Chain, Unwind, Screw Corner | | |
| 42 | Breather | | |
| 43-48 | Long Way, Lasso, Swap, Squatter, Which Nail, Chain (some elastic) | | |
| 49 | Breather: movable post | **Sticky** | Single-type 51, twist 53 (tow). |
| 50-54 | Sticky movable post, tow, Hook, Chain, Float Order | | |
| 55-100 | All archetypes, 3 to 6 ropes, two or three mechanics per level from 62 on | | Breathers at 55, 62, 68, 75, 82, 88, 94. Finale run 95 to 100 (the peaks). |

**Archetype budget (100 levels):** Hook 11, Chain 11, Long Way 9, Decoy Slots 8, Nest 7, Lasso 6, Swap 5, Squatter 5, Screw Corner 5, Post First 4, Unwind 5, Coat on a Nail 4, Which Nail 3, Caught Under 4, Float Order 3, Finale (mixed, 2 to 3 archetypes) 10. Core wrap archetypes (Hook, Chain, Long Way, Nest, Lasso, and the four Hang archetypes) are 58 of 100; support archetypes are 32; finale 10. Elastic and sticky are modifiers on these archetypes, about 12 levels each.

## 8. What the tools need (plan only)

- **Generator (new).** Slots first, routes by the visibility-graph shortest path already in `gen_designed.py` (reuse it), rope lengths, the reject tests of section 2 (including finger spacing), then a start-board builder. The old barrier template is dropped.
- **Solver (new, the big job).** Search over macro moves ("drag pin P to a slot or parking spot Q") on an **abstract model** (pin positions, which side of each pin each rope lies on, hang or float state). The random-order and greedy bots also run on this model. Only the best solution found is replayed in the real physics; the replay must win. Risk: the abstract model must be good enough that the replay almost always passes (today 2 of 100 failed replay after passing the fast check).
- **Prover (`prove_levels.gd`).** Keep. Change the check from "every shortcut fails" to "stored solution wins in the physics, and the bots fail on the model".
- **Smoke test.** Keep. It needs one level with `generator == "hand"` (`_load_hand_level()`), so move one hand-made fixture outside the shipped set before the old levels are scrapped.
- **Editor.** Keep. Use it to fix start boards by hand.
- **Assembler.** Change the order to the sawtooth score, add the archetype budget, the 5-level window rule and the start-board quotas. **Hand-edited files are no longer deleted: done in commit `8942161`.**
- **Physics fix P.1 first.** The rope code must let slack slide off a pin (section 3); the generator does not work around it.

## 9. Decisions (Sean, 19 Dec)

1. Weight and balloon: gravity decides the rope's shape. Weight ropes hang from a pin like a coat on a nail; balloon ropes float and are caught under a pin. Puzzles are about which pin and in what order (section 4B).
2. Loose ropes are allowed only where a weight or balloon needs it, at most about 5 levels.
3. If a sticky pin is released in range of both a slot and a rope, the slot wins.
4. Scrap levels 1 to 3; the fixed-pin intro moves to level 18.
5. A colour may have more slots than pins; it is introduced in an easy level first (level 3).

Other changes made: mirror and ghost removed from the first 100 (section 11); Unwind cut to about 5 levels and Post First to 4 (support archetypes); sawtooth difficulty with breathers; finger spacing; X and T are declared or manual; bots run on the abstract model; slack-that-bunches is a physics bug (P.1); the assembler fix is committed.

**Sticky check:** `tests/smoke_test.gd` has `_test_sticky_pin()` (a sticky pin on a level's rope follows that rope). The full smoke test (default mode) was run on 19 Dec after the assembler fix: PASS, 0 failures, including that sticky test. No sticky rework needed.

## 10. Changes I would make to `design.md` and `ROADMAP.md` (not made)

**`docs/design.md`**
- Rope rules, "Rope length": add that a rope's length is the shortest route that avoids all other ropes and pins, so wrapping another rope's pin is normal and counts as solved.
- Pins table: intro levels weight 12, fixed pin 18 ("optional extra, rare"), balloon 24, elastic 36, sticky 49. Mirror and ghost rows marked "future update (not in the first 100 levels)". Weight and balloon rows describe hanging from and being caught under a pin.
- Delete the "Forced use of a fixed pin" bullet and the "Fixed pins are used often from level 4" bullet; replace with the non-obvious-not-unique principle and a link to `docs/level-design.md`. Sticky row is already correct.
- "Timer & stars": replace "more ropes, more crossings and repeated wraps" with the metrics of section 5 and the sawtooth curve.
- "Progression": replace the scrambled-solved-layouts text with the solved-state-first method and archetypes.
- "Level 1": rewrite to match the new level 1.

**`docs/ROADMAP.md`**
- Reopen 4.4 (levels 1 to 100 scrapped) and reword 4.3 (sawtooth with breathers, not a steady rise).
- New task **P.1 (physics bug): slack that bunches in a rope never slides off a pin.** Fix it in the rope code with a regression test, before the generator. Put it ahead of the new generator tasks.
- Add 4.6 approve `docs/level-design.md` (GATE for Sean), 4.7 prototype 3 hang and 3 float levels (draped rope holds, loose rope), 4.8 solved-state-first generator, 4.9 abstract-model solver and metrics, 4.10 assembler budget, window and quota rules, 4.11 build and prove 100 levels, 4.12 phone check of finger spacing, 4.13 playtest and retune.
- 3B.6 and 3B.7 notes: mark the random ladder and the `gen_designed.py` barrier template as superseded. Mirror and ghost move to a "Future update" phase.
- GATE 4: add the archetype budget, start-board quotas and finger-spacing check to what Sean tests.

**`.claude/skills/pin-types/SKILL.md`** (ask first, it is a skill): add one line to Weight and Balloon about hanging from or being caught under a resting pin if the prototype confirms it; no change to Sticky.

## 11. Future update: mirror and ghost

Not in the first 100 levels. Kept here so they can come back in an update.

### Mirror (held pin moves opposite to the finger)
- **Reach and ratchet.** The pin mirrors around its grab point and is clamped to the board, so one drag only reaches a limited area. Far slots need two or more grabs.
- **Awkward route.** Combined with Long Way or Chain, the player plans the route in reverse.
- **Note:** every mirror level is solvable with enough grabs, so the forcing is in the planning, not the structure. Always pair it with an archetype.

### Ghost rope (knocked loose if anything touches it once locked)
- **Placed last.** Once locked, any rope or pin touching it knocks it loose, so it goes in last along a clear path.
- **Chain + ghost:** the ghost is the last link, seated after every rope it passes near.
- **Eggshell:** the ghost's route has under 30 px clearance from a neighbour, so its seating must be gentle and exact.
