"""Plain tight tangle (levels 1 and 2): no wrap. Two or three ropes whose solved shapes are side by side; at the start they
cross, and the player just drags each end to its slot. The only level type where the greedy bot may win."""
from . import common as c

ARCH = "plain"
NO_WRAP = True
EXEMPT_GREEDY = True


def make(rng, tier, special=None):
    n = 2 + (1 if tier >= 1 else 0)
    cols = c.colors(rng, n)
    x0 = rng.uniform(170, 260)
    gap = rng.uniform(150, 210)
    ropes = []
    for k in range(n):
        x = x0 + k * gap
        ropes.append(c.rope(cols[k], (x, rng.uniform(300, 420)), (x + rng.uniform(-30, 30), rng.uniform(720, 900)), slack=0.05))
    return c.finish(ARCH, rng, ropes, tier)
