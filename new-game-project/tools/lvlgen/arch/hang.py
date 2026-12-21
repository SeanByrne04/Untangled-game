"""Hang (weight): a wall stands with its tip up like a nail; the wrapper's slots are on either side below the tip, so it
hangs over the nail like a coat, weights on both ends. Tier 1 (Which Nail) adds a second nail close to the first as a decoy
and a third rope."""
import math

from . import common as c
from .. import geom as g

ARCH = "hang"


def make(rng, tier, special=None):
    cols = c.colors(rng, 2 + (1 if tier >= 1 else 0) + (1 if tier >= 2 else 0))
    x = rng.uniform(220, 500)
    top = rng.uniform(330, 560)
    ln = rng.uniform(200, 320)
    ropes = [c.rope(cols[0], (x, top), (x + rng.uniform(-20, 20), top + ln), slack=0.02)]
    routes = c.routes_of(ropes)
    s1, s2, _ = c.hook_slots(routes[0], 0, rng, t=(70, 130), h=(55, 80))
    ropes.append(c.rope(cols[1], s1, s2, slack=0.02, pins=["standard", "weight"], loose=(rng.random() < 0.15)))
    if tier >= 1:
        # A decoy nail: a second wall tip near the first, at a different height.
        x2 = x + rng.choice([-1, 1]) * rng.uniform(190, 260)
        top2 = top + rng.uniform(-110, 110)
        ropes.append(c.rope(cols[2], (x2, top2), (x2, top2 + rng.uniform(160, 260)), slack=0.02))
    if tier >= 2:
        # A fourth rope: one more wall, on the far side of the first nail, lying clear of everything else.
        x3 = x - (x2 - x) * rng.uniform(0.9, 1.1)
        y3 = rng.uniform(380, 900)
        ropes.append(c.rope(cols[3], (x3, y3), (x3 + rng.uniform(-20, 20), y3 + rng.uniform(140, 220)), slack=0.02))
    return c.finish(ARCH, rng, ropes, tier, special_kind="weight")
