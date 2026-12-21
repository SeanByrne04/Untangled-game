"""Decoy Slots: a colour has more slots than pins. Tier 0: any two of three slots work (the easy teaching form, no wall
in the way). Tier 1 and 2: a hook level where the wrapper's colour also has one or two decoy slots that no pairing can
use (too far for the rope, or across the wall)."""
import math

from . import common as c
from .. import geom as g

ARCH = "decoy"


def make(rng, tier, special=None):
    cols = c.colors(rng, 2 + (1 if tier == 2 else 0))
    if tier == 0:
        a, b = c.wall(rng, (140, 260))
        ropes = [c.rope(cols[0], a, b, slack=0.04), c.rope(cols[1], (rng.uniform(120, 600), rng.uniform(200, 400)), (rng.uniform(120, 600), rng.uniform(520, 700)), slack=0.04)]
        r = ropes[1]
        third = (rng.uniform(120, 600), rng.uniform(800, 1050))
        return c.finish(ARCH, rng, ropes, tier, extra_slots=[(cols[1], third)], any_pair=True)
    a, b = c.wall(rng, (190, 330))
    ropes = [c.rope(cols[0], a, b, slack=0.02)]
    routes = c.routes_of(ropes)
    s1, s2, _ = c.hook_slots(routes[0], rng.choice([0, 1]), rng)
    ropes.append(c.rope(cols[1], s1, s2, slack=0.02))
    length = g.dist(s1, s2) * 1.6
    extra = []
    for _ in range(tier):
        # A decoy slot well beyond the rope's reach from either real slot.
        for _try in range(30):
            d = (rng.uniform(100, 620), rng.uniform(180, 1080))
            if min(g.dist(d, s1), g.dist(d, s2)) > 380 and all(g.dist(d, p) > 100 for p in (a, b)):
                extra.append((cols[1], d))
                break
    if tier == 2:
        a3, b3 = c.wall(rng, (120, 220))
        ropes.append(c.rope(cols[2], a3, b3, slack=0.1))
    return c.finish(ARCH, rng, ropes, tier, extra_slots=extra)
