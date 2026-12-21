"""Screw Corner: a fixed screw closes the short way round a wall (it sits 73 px from the wall's pin), so the runner's route
bends round the screw on the long side. Take the screw away and the short way opens."""
import math

from . import common as c
from .. import geom as g

ARCH = "screw"


def make(rng, tier, special=None):
    cols = c.colors(rng, 2 + (1 if tier >= 1 else 0))
    a, b = c.wall(rng, (200, 340), vertical=rng.choice([True, False]))
    ropes = [c.rope(cols[0], a, b, slack=0.02)]
    routes = c.routes_of(ropes)
    end = rng.choice([0, 1])
    pin = routes[0][0] if end == 0 else routes[0][-1]
    other = routes[0][-1] if end == 0 else routes[0][0]
    u = g.unit(g.sub(pin, other))
    perp = (-u[1], u[0])
    # Runner flanks the middle of the wall; the screw sits just past the chosen tip, closing that end.
    mid = g.lerp(pin, other, rng.uniform(0.12, 0.35))  # nearer the screwed end, so that end is the short way round
    off = rng.uniform(80, 120)
    ropes.append(c.rope(cols[1], g.add(mid, g.mul(perp, off)), g.sub(mid, g.mul(perp, off)), slack=0.02))
    screw = g.add(pin, g.mul(u, rng.uniform(72.6, 74.0)))
    anchors = [screw]
    if tier >= 1:
        a3, b3 = c.wall(rng, (120, 220))
        ropes.append(c.rope(cols[2], a3, b3, slack=0.1))
    return c.finish(ARCH, rng, ropes, tier, anchors=anchors, special_kind="screw")
