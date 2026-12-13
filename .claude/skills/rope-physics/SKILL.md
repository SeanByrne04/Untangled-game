---
name: rope-physics
description: How ropes are simulated in Rope Untangle - verlet/position-based ropes with fixed length, rope-rope collision and over/under layering. Use when writing or debugging rope movement, dragging, collision, crossings, the win check, or performance of the simulation.
---

# Rope physics

Custom simulation in GDScript, **not** Godot's built-in physics bodies (joint chains are jittery and hard to control on mobile).

## Model
- A rope = an ordered array of points (`PackedVector2Array` positions + previous positions), ~12-30 points depending on length.
- Each point also has a **layer height** (float). Rope draw order and crossing logic use it.
- Both end points are attached to pins. A pin's position is authoritative while held.

## Step (run in `_physics_process`, fixed timestep)
1. Verlet integrate free points (small gravity only if the design needs it; default none - top-down board).
2. Apply damping (~0.98) so ropes settle quickly.
3. Repeat N iterations (start with 8-12):
   - Distance constraints between neighbours (keep segment length = rope length / segments).
   - Pin constraints (end points snap to their pin).
   - Rope-rope collision: segment-segment closest distance; if closer than rope thickness **and the ropes are on the same layer at that point**, push apart. Ropes at different heights at a crossing do not collide there - that's what makes a crossing.
4. Update crossing list (see below).

## Fixed length & dragging
- Drag moves the held pin to the finger, but clamp it so the rope's total constraint error stays bounded; if the finger moves beyond reach, the rope pulls taut and drags connected ropes rather than stretching.
- Elastic ropes: same model, but the distance constraint is soft (stiffness < 1) with a max stretch (e.g. 1.5x rest length).

## Crossings / layering
- Keep an explicit list of crossings: (rope A segment, rope B segment, which is on top).
- **Crossings are persistent.** Once created, a crossing keeps its over/under order while it slides along the two ropes. Grabbing, tapping or dragging must never flip an existing crossing or raise a whole rope's draw order.
- **Only the held pin is lifted.** The pin (and at most the 1-2 segments touching it, so it can pass over ropes) ignores collision while held. When the dragged end crosses another rope, a *new* crossing is created with the dragged rope on top.
- **Crossings disappear only by sliding off a rope end** (the crossing point passes the last segment of either rope). Never delete or flip a crossing for any other reason.
- **Over only.** The held end never passes under a rope. A crossing never slides off the held end while the held rope is the lower one.
- **Twists.** Repeated crossings of the same two ropes with alternating tops are a wrap. They persist, stack and must each be unwound.
- **Taps do nothing:** a pin only counts as grabbed/moved after the finger travels past a drag threshold (~10 px). A tap with no drag must not change heights, crossings or draw order, and does not count as a move.
- Rendering: draw ropes sorted by layer, and at each crossing make sure the top rope is drawn over the bottom one (draw per-segment if needed).

## Smoothness (ropes must look and feel soft, never jagged)
- **Enough points:** segment length around 8-12 px (a long rope may have 60+ points). Simulation cost is fine at this scale.
- **Stronger solver:** 20-30 constraint iterations per step, or 2-4 substeps per physics frame with fewer iterations each. Physics tick 60-120 Hz.
- **Bending resistance:** add a soft constraint between points i and i+2 (stiffness ~0.1-0.3) so the rope curves instead of folding into sharp kinks.
- **Gentle pin movement:** the held pin follows the finger with smoothing (lerp) and a small max step per substep (~10-15 px), so fast drags don't yank the rope.
- **Collision without jitter:** resolve collisions inside the iteration loop, split the correction between both ropes, use a small margin, and don't over-correct (stiffness < 1).
- **Settle:** damping ~0.97-0.99; when every point is nearly still, stop moving points (sleep) until something changes.
- **Smooth rendering:** draw the rope through a smoothed curve of the simulation points (Catmull-Rom or Curve2D tessellation), not straight point-to-point segments. Round joints and round caps, antialiased.
- Acceptance: dragging slowly or quickly never produces visible sharp corners, and a rope at rest doesn't wobble.

## Win check
- All pins in a slot of their own colour (top or bottom row) **and** crossing list empty.
- Check only when the simulation has settled (max point velocity below a threshold) to avoid flicker wins.

## Performance targets
- 60 fps on a low-end Android phone with 6 ropes x 30 points.
- Avoid allocations per frame; reuse arrays. Profile before optimising.

## Debug
- A debug overlay toggle (F3 in editor) showing points, constraints, crossings and top/bottom markers.
