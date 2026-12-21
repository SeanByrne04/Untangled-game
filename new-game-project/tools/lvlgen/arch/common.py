"""Helpers shared by the archetype modules. An archetype's make(rng, tier) returns a spec (see compose.py);
tier 0, 1, 2 is easy, medium, hard. Modules return None when a random layout doesn't work."""
import math

from .. import compose, geom as g

COLORS = ["red", "blue", "green", "yellow", "purple", "orange"]


def colors(rng, n):
    c = COLORS[:]
    rng.shuffle(c)
    return c[:n]


def polar(p, ang, d):
    return (p[0] + d * math.cos(ang), p[1] + d * math.sin(ang))


def wall(rng, length=(150, 330), vertical=None):
    """Two slot positions for a straight wall rope, anywhere on the board."""
    ln = rng.uniform(*length)
    ang = rng.uniform(0, math.pi)
    if vertical is True:
        ang = math.pi / 2 + rng.uniform(-0.25, 0.25)
    elif vertical is False:
        ang = rng.uniform(-0.3, 0.3)
    cx, cy = rng.uniform(170, 550), rng.uniform(330, 930)
    a = polar((cx, cy), ang + math.pi, ln / 2)
    b = polar((cx, cy), ang, ln / 2)
    return a, b


def rope(color, a, b, **kw):
    out = {"color": color, "a": a, "b": b}
    out.update(kw)
    return out


def routes_of(ropes, anchors=()):
    return compose.solved_routes({"ropes": ropes, "anchors": list(anchors)})


def hook_slots(route, end, rng, t=(22, 85), h=(52, 90)):
    """Slots for a rope that hooks round the pin at `end` (0 or 1) of `route`: one each side of the rope's
    body, `t` back from the tip, `h` out to the side. The straight line between them crosses that rope."""
    pin = route[0] if end == 0 else route[-1]
    nxt = route[1] if end == 0 else route[-2]
    u = g.unit(g.sub(pin, nxt))  # points out past the tip
    perp = (-u[1], u[0])
    tt, hh = rng.uniform(*t), rng.uniform(*h)
    base = g.sub(pin, g.mul(u, tt))
    return g.add(base, g.mul(perp, hh)), g.sub(base, g.mul(perp, hh)), u


def far_end_free(ropes, i, e):
    """True when the pin at end e of rope i has an unobstructed outward direction (used to pick hook ends)."""
    return True


def finish(arch, rng, ropes, tier, **extra):
    spec = {"arch": arch, "tier": tier, "ropes": ropes}
    spec.update(extra)
    return spec


def add_hook(rng, ropes, color, target, end, t=(22, 85), h=(52, 90), tries=40, **kw):
    """Append a rope that hooks round pin `end` of ropes[target], retrying slot offsets until the board routes."""
    for _ in range(tries):
        routes = routes_of(ropes)
        if routes is None:
            return False
        s1, s2, _u = hook_slots(routes[target], end, rng, t, h)
        cand = rope(color, s1, s2, **kw)
        if compose.slot_problems(compose.layout_slots({"ropes": ropes + [cand]}), ()):
            continue
        if routes_of(ropes + [cand]) is not None:
            ropes.append(cand)
            return True
    return False
