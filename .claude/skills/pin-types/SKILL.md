---
name: pin-types
description: Exact behaviour specs for every pin and rope type in Rope Untangle (standard, fixed, weight, balloon, sticky, mirror, elastic rope, ghost rope) and how to add a new one. Use when implementing, debugging or designing levels with a specific pin type.
---

# Pin types

All pins extend a base `Pin` class (`new-game-project/scripts/pins/pin.gd`) with hooks:
`on_grab()`, `on_drag(pos)`, `on_release()`, `physics_step(delta)`, `can_grab() -> bool`.
Pins snap into a slot when released within the snap radius of a free slot.

## Standard
- Grab, drag, release. Stays exactly where released (or snaps into a nearby slot).

## Fixed pin (anchor)
- Never moves and cannot be grabbed. Ropes cannot pass over it, so a rope has to wrap round it. Needs no slot.
- As a rope end ("fixed" pin type) the end is stuck in place and only the other end is dragged.

## Weight
- Gravity is always on (not only on release): a pin not in a slot falls straight down (accelerating, capped speed) and keeps trying to fall again when it hangs.
- Stops when it lands on: a slot, the bottom edge, or a rope segment beneath it (rests on top of the rope - and its weight pulls that rope down a little), or when its own rope is taut.
- Its own rope is dragged along by the fall (fixed length).
- Two weights on one rope pull against each other until the rope is taut. A weight and a balloon on one rope balance out when the rope has no slack.
- While held, behaves like Standard.
- Visual: heavier, darker pin; tiny thud + haptic on landing.

## Balloon
- Mirror of Weight: always pulled upward at a gentle constant speed until it hits a slot, the top edge, a rope above it, or its rope goes taut.
- Pulls its rope upward as it rises. Balances with a weight on the same rope (see Weight).

## Sticky
- On release, finds the nearest point on any **other** rope within a radius; if found, attaches to that point and follows it as that rope moves.
- Can be grabbed again to detach.
- If nothing is in range, behaves like Standard.

## Mirror
- The held pin moves opposite to the finger (left moves it right, up moves it down).

## Elastic rope (rope type, not a pin)
- Has a rest length; can stretch up to ~1.5x under tension; springs back when released, pulling whatever it's caught on.
- Levels set the rest length to the solved route length / 1.35, so the solved rope is stretched to about 90% of its limit. It must never have spare slack. Can carry any pin type (for example weight + elastic).
- Visual: slightly thinner, striped, stretches visibly.

## Ghost rope (rope type)
- Once both ends are locked in slots, any other rope or pin touching it makes it a ghost: it leaves its slots and falls to the bottom of the screen and must be placed again.

## Adding a new pin type
1. Write its spec here first (behaviour on grab/drag/release, what stops it, visuals).
2. Subclass `Pin`; no special cases inside rope physics unless unavoidable.
3. Add an intro level where it is required, then a level made only of that type, then mix it with older types.
4. Update the pin table in `docs/design.md`.
