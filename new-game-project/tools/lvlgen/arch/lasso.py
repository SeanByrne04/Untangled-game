"""Lasso: two pins of different ropes sit 72-74 px apart (too close for a rope to pass between), so the rope has to go
round the pair. Tier 1 adds a third pin to the cluster, tier 2 a second lasso."""
import math

from . import common as c
from .. import geom as g

ARCH = "lasso"


def make(rng, tier, special=None):
    cols = c.colors(rng, 3 + tier)
    ang = rng.uniform(0, math.pi)
    centre = (rng.uniform(220, 500), rng.uniform(430, 830))
    gap = rng.uniform(72.6, 73.8)
    p1 = c.polar(centre, ang, gap / 2)
    p2 = c.polar(centre, ang + math.pi, gap / 2)
    # Two ropes leave the pair in different directions.
    d1 = c.polar(p1, ang + rng.uniform(-0.6, 0.6), rng.uniform(170, 300))
    d2 = c.polar(p2, ang + math.pi + rng.uniform(-0.6, 0.6), rng.uniform(170, 300))
    ropes = [c.rope(cols[0], p1, d1, slack=0.02), c.rope(cols[1], p2, d2, slack=0.02)]
    # The lasso: slots either side of the pair, across the line between them.
    perp = ang + math.pi / 2
    off = rng.uniform(95, 140)
    along = rng.uniform(-20, 20)
    q1 = c.polar(c.polar(centre, ang, along), perp, off)
    q2 = c.polar(c.polar(centre, ang, along), perp + math.pi, off)
    ropes.append(c.rope(cols[2], q1, q2, slack=0.02))
    if tier >= 1:
        a3, b3 = c.wall(rng, (120, 220))
        ropes.append(c.rope(cols[3], a3, b3, slack=0.06))
    if tier == 2:
        a4, b4 = c.wall(rng, (120, 200))
        ropes.append(c.rope(cols[4], a4, b4, slack=0.06))
    return c.finish(ARCH, rng, ropes, tier)
