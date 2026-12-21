"""Chain: A hooks round B's pin, B hooks round C's pin, and so on. Seat them in the wrong order and an earlier rope
lies across a later pin's slot. Tier 0 is three ropes, 1 four, 2 five."""
from . import common as c

ARCH = "chain"


def make(rng, tier, special=None):
    n = 3 + tier
    cols = c.colors(rng, n)
    for _attempt in range(12):
        a, b = c.wall(rng, (150, 280))
        ropes = [c.rope(cols[0], a, b, slack=0.02)]
        for k in range(1, n):
            # Hook round the newest rope's free end, trying one end then the other.
            options = [(len(ropes) - 1, 0), (len(ropes) - 1, 1)] + [(j, e) for j in range(len(ropes) - 1) for e in (0, 1)]
            if not any(c.add_hook(rng, ropes, cols[k], j, e, t=(32, 52), h=(70, 100), slack=0.02, tries=6) for j, e in options):
                break
        else:
            return c.finish(ARCH, rng, ropes, tier)
    return None
