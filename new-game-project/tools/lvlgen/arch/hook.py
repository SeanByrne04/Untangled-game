"""Hook: a short wall rope sits seated; another rope's slots are on opposite sides of the wall's tip, so it has to hook
round the pin. Tier 1 adds a second hook on the other tip, tier 2 a third rope plus a plain decoy rope."""
from . import common as c
from .. import geom as g

ARCH = "hook"


def make(rng, tier, special=None):
    cols = c.colors(rng, 2 + tier + (1 if tier == 2 else 0))
    a, b = c.wall(rng, (170, 330))
    ropes = [c.rope(cols[0], a, b, slack=0.02)]
    first_end = rng.choice([0, 1])
    if not c.add_hook(rng, ropes, cols[1], 0, first_end, slack=0.02):
        return None
    if tier >= 1:
        # Second hook on the wall's other end.
        if not c.add_hook(rng, ropes, cols[2], 0, 1 - first_end, slack=0.02):
            return None
    if tier == 2:
        a2, b2 = c.wall(rng, (100, 200))
        ropes.append(c.rope(cols[3], a2, b2, slack=0.1))
    return c.finish(ARCH, rng, ropes, tier)
