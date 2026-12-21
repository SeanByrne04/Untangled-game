"""Reject tests on a solved-state spec (docs/level-design.md section 2) and on the finished level (start board, bots)."""
from . import geom as g
from . import compose


def pin_circles(spec, skip_rope):
    out = []
    for k, r in enumerate(spec["ropes"]):
        if k != skip_rope:
            out += [(tuple(r["a"]), g.PIN_CLEAR), (tuple(r["b"]), g.PIN_CLEAR)]
    out += [(tuple(a), g.PIN_CLEAR) for a in spec.get("anchors", [])]
    return out


def direct_blocked(spec, routes, i):
    """The straight line between rope i's slots is crossed by another solved rope or comes within clearance of another pin."""
    a, b = tuple(spec["ropes"][i]["a"]), tuple(spec["ropes"][i]["b"])
    for j, q in enumerate(routes):
        if j != i and g.path_crossings([a, b], q):
            return True
    return any(g.seg_point(c, a, b) < r - 0.5 for c, r in pin_circles(spec, i))


def core_and_direct(spec, routes):
    """(number of core ropes, whether the direct route works for every rope). A core rope has its straight line blocked
    or a route at least 1.25 times the straight distance."""
    core = 0
    for i, r in enumerate(routes):
        straight = g.dist(tuple(spec["ropes"][i]["a"]), tuple(spec["ropes"][i]["b"]))
        if direct_blocked(spec, routes, i) or g.length(r) >= 1.25 * straight:
            core += 1
    return core, core == 0


def long_way_fits(spec, routes, lengths):
    """For each bent rope, the next-best route (round the other side of an obstacle it hugs) is no longer than the rope."""
    for i, route in enumerate(routes):
        if len(route) < 3:
            continue
        circles = pin_circles(spec, i)
        walls = [s for j, q in enumerate(routes) if j != i for s in g.segs(q)]
        a, b = tuple(spec["ropes"][i]["a"]), tuple(spec["ropes"][i]["b"])
        for v in route[1:-1]:
            hug = min(circles, key=lambda cr: abs(g.dist(v, cr[0]) - cr[1]), default=None)
            if hug is None:
                continue
            c = hug[0]
            u = g.unit(g.sub(v, c))
            blocker = (c, g.add(c, g.mul(u, 700)))
            alt = g.route(a, b, circles, walls + [blocker], lengths[i] * 1.0005)
            if alt is not None:
                return True
    return False


def decoy_pairs_fail(spec, routes, lengths):
    """Every pairing of a colour's slots other than the intended one must fail (too long, or blocked)."""
    extra = {}
    for col, p in spec.get("extra_slots", []):
        extra.setdefault(col, []).append(tuple(p))
    for col, decoys in extra.items():
        for i, r in enumerate(spec["ropes"]):
            if r["color"] != col:
                continue
            pool = [tuple(r["a"]), tuple(r["b"])] + decoys
            circles = pin_circles(spec, i)
            walls = [s for j, q in enumerate(routes) if j != i for s in g.segs(q)]
            for x in range(len(pool)):
                for y in range(x + 1, len(pool)):
                    if (x, y) == (0, 1):
                        continue
                    path = g.route(pool[x], pool[y], circles + [(p, g.PIN_CLEAR) for k, p in enumerate(pool) if k not in (x, y)], walls, lengths[i] * 1.0005)
                    if path is not None:
                        return False
    return True


def spec_ok(spec, arch):
    """None when the spec passes, else the reason."""
    routes = compose.solved_routes(spec)
    if routes is None:
        return "no route"
    core, direct = core_and_direct(spec, routes)
    if getattr(arch, "NO_WRAP", False):
        return None
    if direct and spec["arch"] not in ("decoy",):
        return "direct works for every rope"
    lengths = [g.length(r) * (1 + spec["ropes"][i].get("slack", 0.02)) for i, r in enumerate(routes)]
    if not getattr(arch, "EXEMPT_LONG_WAY", False) and not spec.get("any_pair"):
        if long_way_fits(spec, routes, lengths):
            return "long way fits"
    if spec.get("extra_slots") and not spec.get("any_pair") and not decoy_pairs_fail(spec, routes, lengths):
        return "decoy pairing works"
    return None


def signature(level, cell=90):
    return frozenset((round(s["at"][0] / cell), round(s["at"][1] / cell), s["color"]) for s in level["slots"]) | frozenset(
        (round(a[0] / cell), round(a[1] / cell), "anchor") for a in level.get("anchors", []))


def similar(sig_a, sig_b):
    if not sig_a or not sig_b:
        return False
    return len(sig_a & sig_b) / len(sig_a | sig_b) > 0.6


def shape_signature(level, cell=60):
    """Slot layout with position and colour removed (centred on its centroid), plus its left-right mirror: two levels
    that are the same shape moved or mirrored on the board count as the same level."""
    pts = [tuple(s["at"]) for s in level["slots"]] + [tuple(a) for a in level.get("anchors", [])]
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    flat = frozenset((round((p[0] - cx) / cell), round((p[1] - cy) / cell)) for p in pts)
    mirror = frozenset((-x, y) for x, y in flat)
    return flat, mirror


def same_shape(a, b):
    def j(x, y):
        return len(x & y) / len(x | y)
    return max(j(a[0], b[0]), j(a[0], b[1])) > 0.7
