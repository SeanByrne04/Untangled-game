"""Swap: two (or three) side-by-side ropes whose pins start beside each other's slots, so dragging straight to the nearest
slot crosses them; they have to trade places, parking one end on the way."""
import math

from . import common as c
from .. import geom as g

ARCH = "swap"
NO_WRAP = True


def make(rng, tier, special=None):
    n = 2 + (1 if tier == 2 else 0)
    cols = c.colors(rng, n + (1 if tier >= 1 else 0))
    x0 = rng.uniform(150, 260)
    gap = rng.uniform(150, 200)
    y1, y2 = rng.uniform(260, 420), rng.uniform(700, 940)
    ropes = []
    for k in range(n):
        x = x0 + k * gap
        ropes.append(c.rope(cols[k], (x, y1 + rng.uniform(-30, 30)), (x + rng.uniform(-40, 40), y2 + rng.uniform(-30, 30)), slack=0.03))
    if tier >= 1:
        # A short wall across the middle that the swap has to go round.
        ropes.append(c.rope(cols[n], (x0 - 70, 600 + rng.uniform(-40, 40)), (x0 + gap * (n - 1) + 70, 600 + rng.uniform(-40, 40)), slack=0.02))
    # Each rope's pins start beside the next rope's slots.
    near = {}
    for k in range(n):
        o = (k + 1) % n
        near[2 * k] = ropes[o]["a"]
        near[2 * k + 1] = ropes[o]["b"]
    return c.finish(ARCH, rng, ropes, tier, start={"near": near})
