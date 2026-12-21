"""Float (balloon): a wall hangs with its tip down; the wrapper's slots are on either side above the tip, so its balloons lift
it against the pin from below. Tier 1 (Float Order) adds a second pin above that would catch it first."""
from . import common as c

ARCH = "float"


def make(rng, tier, special=None):
    cols = c.colors(rng, 2 + (1 if tier >= 1 else 0) + (1 if tier >= 2 else 0))
    x = rng.uniform(220, 500)
    bottom = rng.uniform(760, 960)
    ln = rng.uniform(200, 320)
    ropes = [c.rope(cols[0], (x + rng.uniform(-20, 20), bottom - ln), (x, bottom), slack=0.02)]
    routes = c.routes_of(ropes)
    s1, s2, _ = c.hook_slots(routes[0], 1, rng, t=(70, 130), h=(55, 80))
    ropes.append(c.rope(cols[1], s1, s2, slack=0.02, pins=["standard", "balloon"], loose=(rng.random() < 0.15)))
    if tier >= 1:
        x2 = x + rng.choice([-1, 1]) * rng.uniform(190, 260)
        b2 = bottom + rng.uniform(-110, 110)
        ropes.append(c.rope(cols[2], (x2, b2 - rng.uniform(160, 260)), (x2, b2), slack=0.02))
    if tier >= 2:
        # A fourth rope: one more wall, on the far side of the first nail, lying clear of everything else.
        x3 = x - (x2 - x) * rng.uniform(0.9, 1.1)
        y3 = rng.uniform(380, 900)
        ropes.append(c.rope(cols[3], (x3, y3), (x3 + rng.uniform(-20, 20), y3 + rng.uniform(140, 220)), slack=0.02))
    return c.finish(ARCH, rng, ropes, tier, special_kind="balloon")
