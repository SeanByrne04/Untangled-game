---
name: pin-types
description: Exact behaviour specs for every pin and rope type in Rope Untangle (standard, weight, balloon, sticky, elastic rope) and how to add a new one. Use when implementing, debugging or designing levels with a specific pin type.
---

# Pin types

All pins extend a base `Pin` class (`new-game-project/scripts/pins/pin.gd`) with hooks:
`on_grab()`, `on_drag(pos)`, `on_release()`, `physics_step(delta)`, `can_grab() -> bool`.
Pins snap into a slot when released within the snap radius of a free slot.

## Standard
- Grab, drag, release. Stays exactly where released (or snaps into a nearby slot).

## Weight
- On release (not in a slot): falls straight down with gravity (accelerating, capped speed).
- Stops when it lands on: a slot, the bottom edge, or a rope segment beneath it (rests on top of the rope - and its weight pulls that rope down a little).
- Its own rope is dragged along by the fall (fixed length).
- While held, behaves like Standard.
- Visual: heavier, darker pin; tiny thud + haptic on landing.

## Balloon
- Mirror of Weight: on release, floats upward at a gentle constant speed until it hits a slot, the top edge, or a rope above it.
- Pulls its rope upward as it rises.

## Sticky
- On release, finds the nearest point on any **other** rope within a radius; if found, attaches to that point and follows it as that rope moves.
- Can be grabbed again to detach.
- If nothing is in range, behaves like Standard.

## Elastic rope (rope type, not a pin)
- Has a rest length; can stretch up to ~1.5x under tension; springs back when released, pulling whatever it's caught on.
- Visual: slightly thinner, striped, stretches visibly.

## Adding a new pin type
1. Write its spec here first (behaviour on grab/drag/release, what stops it, visuals).
2. Subclass `Pin`; no special cases inside rope physics unless unavoidable.
3. Add a milestone level where it is required, plus 2-3 easy follow-up levels.
4. Update the pin table in `docs/design.md`.
