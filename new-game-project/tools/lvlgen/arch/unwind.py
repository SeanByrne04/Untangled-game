"""Unwind: an easy solved state (two or three parallel ropes) that starts twisted: ropes cross each other two or three
times, taking turns on top."""
from . import common as c

ARCH = "unwind"
NO_WRAP = True


def make(rng, tier, special=None):
    cols = c.colors(rng, 2)
    x0 = rng.uniform(120, 160)
    gap = rng.uniform(300, 312)
    top, bot = rng.uniform(260, 380), rng.uniform(760, 900)
    ropes = [c.rope(cols[k], (x0 + k * gap, top + rng.uniform(-20, 20)), (x0 + k * gap, bot + rng.uniform(-20, 20)), slack=0.12) for k in range(2)]
    return c.finish(ARCH, rng, ropes, tier, start={"weave": True, "twists": 2 + (1 if tier >= 1 else 0)})
