"""Nest: build from the inside out. The inner rope hooks the wall's tip; the next rope hooks the same tip from further out,
round the inner one's arc; tier 2 adds a third layer."""
from . import common as c

ARCH = "nest"


def make(rng, tier, special=None):
    layers = 2 + (1 if tier >= 1 else 0)
    cols = c.colors(rng, 1 + layers)
    # A vertical wall near the middle: the outer layers reach ~300 px to either side.
    cx, cy, ln = rng.uniform(330, 390), rng.uniform(560, 700), rng.uniform(220, 340)
    a, b = (cx, cy - ln / 2), (cx + rng.uniform(-15, 15), cy + ln / 2)
    ropes = [c.rope(cols[0], a, b, slack=0.02)]
    end = rng.choice([0, 1])
    t, h = 34.0, 66.0
    for k in range(layers):
        if not c.add_hook(rng, ropes, cols[1 + k], 0, end, t=(t, t + 8), h=(h, h + 6), slack=0.02):
            return None
        t += rng.uniform(26, 36)
        h += rng.uniform(78, 92)
    return c.finish(ARCH, rng, ropes, tier)
