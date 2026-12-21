"""Long Way: a wall of ropes (or the board edge) blocks the short way; the runner's slots sit on opposite sides and its
route goes the long way round the wall's open end. The short end is closed by the board edge. Tier 2 adds a second wall."""
import math

from . import common as c

ARCH = "long_way"
EXEMPT_LONG_WAY = True


def make(rng, tier, special=None):
    cols = c.colors(rng, 2 + tier)
    y = rng.uniform(420, 840)
    left_open = rng.random() < 0.5
    ln = rng.uniform(300, 420)
    x_edge = 640.0 if left_open is False else 80.0
    far = x_edge - ln if not left_open else x_edge + ln
    a, b = (x_edge, y), (far, y + rng.uniform(-40, 40))
    ropes = [c.rope(cols[0], a, b, slack=0.02)]
    mid = (a[0] + b[0]) / 2
    sx = rng.uniform(-60, 60)
    r1 = (mid + sx, y - rng.uniform(95, 150))
    r2 = (mid - sx * 0.5, y + rng.uniform(95, 150))
    ropes.append(c.rope(cols[1], r1, r2, slack=0.02))
    if tier >= 1:
        # A second wall below, from the open side, so the way back is also bent.
        y2 = y + rng.uniform(260, 320)
        x2 = far if rng.random() < 0.5 else x_edge
        c_len = rng.uniform(220, 320)
        a2 = (x2, y2)
        b2 = (x2 + (c_len if x2 < 360 else -c_len), y2 + rng.uniform(-30, 30))
        ropes.append(c.rope(cols[2], a2, b2, slack=0.02))
        # The runner's lower slot moves below that wall, so it must pass both.
        ropes[1]["b"] = (mid, y2 + rng.uniform(95, 140))
    if tier == 2:
        ropes.append(c.rope(cols[3], (rng.uniform(150, 550), 190), (rng.uniform(150, 550), 190 + rng.uniform(90, 180)), slack=0.08))
    return c.finish(ARCH, rng, ropes, tier)
