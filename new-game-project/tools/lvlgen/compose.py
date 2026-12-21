"""From a solved-state spec to a level file: routes, lengths, start board, crossings, replay line.

A spec (made by an archetype module in arch/) is a dict:
  arch, ropes: [{color, a, b, pins, type ('normal'|'elastic'), ratio (elastic route/rest), slack, route (optional fixed polyline)}],
  extra_slots: [(color, (x, y))], anchors: [(x, y)],
  start: {"pre": rope index whose first end starts in its own slot,
          "squat": (rope index, end, slot index) a pin starting in another colour's slot,
          "fixed": {pin index: (x, y)} start positions to keep}
Ropes are routed in list order: the wall first, every later rope round the earlier ones.
"""
import math
import random

from . import geom as g
from .model import Model, FINGER_GAP

ELASTIC_FIT = 1.35
MIN_CROSS = 1
MAX_CROSS = 9
COLOR_ORDER = ["red", "blue", "green", "yellow", "purple", "orange"]


def solved_routes(spec):
    """Taut routes of every rope in the solved board, or None. Also checks rope-to-rope clearance."""
    pins = []
    for r in spec["ropes"]:
        pins += [tuple(r["a"]), tuple(r["b"])]
    routes = []
    for i, r in enumerate(spec["ropes"]):
        circles = [(p, g.PIN_CLEAR) for k, p in enumerate(pins) if k // 2 != i] + [(tuple(a), g.PIN_CLEAR) for a in spec.get("anchors", [])]
        walls = [s for q in routes for s in g.segs(q)]
        straight = g.dist(tuple(r["a"]), tuple(r["b"]))
        route = r.get("route") or g.route(tuple(r["a"]), tuple(r["b"]), circles, walls, straight * 2.4 + 160)
        if route is None:
            return None
        for q in routes:
            if g.path_crossings(route, q) or g.min_path_gap(route, q) < g.ROPE_CLEAR - 4:
                return None
        routes.append(route)
    return routes


def layout_slots(spec):
    slots = []
    for r in spec["ropes"]:
        slots += [(r["color"], tuple(r["a"])), (r["color"], tuple(r["b"]))]
    slots += [(c, tuple(p)) for c, p in spec.get("extra_slots", [])]
    return slots


def slot_problems(slots, anchors):
    for i, (_, a) in enumerate(slots):
        if not (g.AREA[0] <= a[0] <= g.AREA[2] and g.AREA[1] <= a[1] <= g.AREA[3]):
            return "slot off board %s" % (a,)
        for _, b in slots[i + 1:]:
            if g.dist(a, b) < g.SLOT_GAP + 0.5:
                return "slots too close"
    for p in anchors:
        if not (g.AREA[0] <= p[0] <= g.AREA[2] and g.AREA[1] <= p[1] <= g.AREA[3]):
            return "anchor off board"
        if any(g.dist(p, s) < 52.5 for _, s in slots):
            return "anchor on a slot"
    return None


def zigzag(rng, a, b, want, bends):
    """A path a -> b of length `want`: bends alternating to either side of the straight line."""
    d = g.dist(a, b)
    if want < d * 1.02:
        return None
    u = g.unit(g.sub(b, a))
    nrm = (-u[1], u[0])
    ts = [0.0] + sorted(rng.uniform(0.08, 0.92) for _ in range(bends)) + [1.0]
    if min(y - x for x, y in zip(ts, ts[1:])) < 0.06:
        return None
    sign = rng.choice([-1, 1])
    w = [0.0] + [sign * (-1) ** i * rng.uniform(0.6, 1.4) for i in range(bends)] + [0.0]

    def make(amp):
        return [(a[0] + (b[0] - a[0]) * t + nrm[0] * amp * k, a[1] + (b[1] - a[1]) * t + nrm[1] * amp * k) for t, k in zip(ts, w)]
    lo, hi = 0.0, 600.0
    for _ in range(50):
        mid = (lo + hi) / 2
        if g.length(make(mid)) < want:
            lo = mid
        else:
            hi = mid
    path = make((lo + hi) / 2)
    return path if all(30 <= x <= 690 and 110 <= y <= 1180 for x, y in path) else None


def resample(path, n):
    total, out = g.length(path), []
    for i in range(n):
        want, acc = total * i / (n - 1), 0.0
        for p, q in zip(path, path[1:]):
            d = g.dist(p, q)
            if acc + d >= want - 1e-9:
                t = (want - acc) / d if d else 0.0
                out.append([round(p[0] + (q[0] - p[0]) * t, 1), round(p[1] + (q[1] - p[1]) * t, 1)])
                break
            acc += d
    return out


def rope_numbers(spec, routes, rng):
    """Length (rest length for elastic) and start path length for each rope."""
    out = []
    for r, route in zip(spec["ropes"], routes):
        rl = g.length(route)
        if r.get("type") == "elastic":
            ratio = r.get("ratio") or rng.uniform(1.22, 1.34)
            rest = rl / ratio
            out.append((rest, rest * ELASTIC_FIT))
        else:
            length = rl * (1.0 + r.get("slack", 0.02))
            if r.get("loose"):
                length *= 1.08
            out.append((length, length))
    return out


def polar(p, ang, d):
    return (p[0] + d * math.cos(ang), p[1] + d * math.sin(ang))


def make_weave(spec, routes, slots, nums, rng, tries=200):
    """Start boards for Unwind: the (roughly parallel) ropes lie twisted, crossing each other `twists` times, taking
    turns on top. Returns paths and crossings with over/under already chosen."""
    n = len(spec["ropes"])
    twists = spec["start"].get("twists", 2)
    slot_pts = [p for _, p in slots]
    for _try in range(tries):
        paths = []
        for i, r in enumerate(spec["ropes"]):
            a0, b0 = tuple(r["a"]), tuple(r["b"])
            sh = 105.0 if i % 2 == 0 else -105.0
            a = (a0[0] + sh, a0[1] + rng.uniform(-8, 8))
            b = (b0[0] + sh, b0[1] + rng.uniform(-8, 8))
            want = nums[i][1]
            d = g.dist(a, b)
            if want < d * 1.01:
                break
            u = g.unit(g.sub(b, a))
            nrm = (-u[1], u[0])
            pts = 14
            lo, hi = 0.0, 220.0
            phase = (math.pi if i % 2 else 0.0)

            def make(amp):
                out = []
                for k in range(pts + 1):
                    t = k / pts
                    lat = amp * math.sin(2 * math.pi * twists * t / 2 + phase) * math.sin(math.pi * t) ** 0.5
                    out.append((a[0] + (b[0] - a[0]) * t + nrm[0] * lat, a[1] + (b[1] - a[1]) * t + nrm[1] * lat))
                return out
            for _ in range(40):
                mid = (lo + hi) / 2
                if g.length(make(mid)) < want:
                    lo = mid
                else:
                    hi = mid
            path = make((lo + hi) / 2)
            if any(not (30 <= x <= 690 and 110 <= y <= 1180) for x, y in path):
                break
            paths.append(path)
        if len(paths) != n:
            continue
        ends = [p for path in paths for p in (path[0], path[-1])]
        if any(g.dist(ends[i], ends[j]) < FINGER_GAP for i in range(len(ends)) for j in range(i + 1, len(ends)) if i // 2 != j // 2):
            continue
        if any(g.dist(p, s) < 100 for p in ends for s in slot_pts):
            continue
        crossings = []
        for i in range(n):
            for j in range(i + 1, n):
                hits = sorted(g.path_crossings(paths[i], paths[j]), key=lambda h: h[1])
                for k, h in enumerate(hits):
                    crossings.append((i, j, h, k % 2 == 0))
        if len(crossings) < twists:
            continue
        return paths, [(i, j, h, top_i) for i, j, h, top_i in crossings]
    return None


WHY = {}


def why(k):
    WHY[k] = WHY.get(k, 0) + 1


def make_start(spec, routes, slots, nums, rng, tries=150):
    """Start ends and zigzag paths. Every end is at least 100 px from every slot (unless the spec asks
    for a pre-seated or squatting end) and at least FINGER_GAP from the ends of other ropes."""
    n = len(spec["ropes"])
    anchors = [tuple(a) for a in spec.get("anchors", [])]
    start = spec.get("start", {})
    slot_pts = [p for _, p in slots]
    for _try in range(tries):
        ends = []
        paths = []
        ok = True
        for i in range(n):
            col = spec["ropes"][i]["color"]
            want = nums[i][1]
            made = None
            for _t in range(60):
                ra = tuple(spec["ropes"][i]["a"])
                rb = tuple(spec["ropes"][i]["b"])
                dlen = rng.uniform(0.84, 0.95) * want
                if rng.random() < 0.5:
                    # b stays put within reach of slot a; a is placed one rope-length away from b.
                    b = polar(ra, rng.uniform(0, 2 * math.pi), rng.uniform(110, max(111, 0.88 * want)))
                    a = polar(b, rng.uniform(0, 2 * math.pi), dlen)
                else:
                    a = polar(rb, rng.uniform(0, 2 * math.pi), rng.uniform(110, max(111, 0.88 * want)))
                    b = polar(a, rng.uniform(0, 2 * math.pi), dlen)
                if not (g.BOARD[0] + 45 <= a[0] <= g.BOARD[2] - 45 and 150 <= a[1] <= 1110 and g.BOARD[0] + 45 <= b[0] <= g.BOARD[2] - 45 and 150 <= b[1] <= 1110):
                    why("off board")
                    continue
                forced = []
                near = start.get("near", {}).get(2 * i)
                if near is not None:
                    a = polar(near, rng.uniform(0, 2 * math.pi), rng.uniform(102, 150))
                    b = polar(a, rng.uniform(0, 2 * math.pi), dlen)
                if start.get("pre") == i:
                    a = ra
                    b = polar(a, rng.uniform(0, 2 * math.pi), dlen)
                    forced.append(0)
                if start.get("squat") and start["squat"][0] == i:
                    _, e, si = start["squat"]
                    if e == 0:
                        a = slots[si][1]
                        b = polar(a, rng.uniform(0, 2 * math.pi), dlen)
                        forced.append(0)
                    else:
                        b = slots[si][1]
                        a = polar(b, rng.uniform(0, 2 * math.pi), dlen)
                        forced.append(1)
                d = g.dist(a, b)
                if d < 0.82 * want or d > 0.97 * want or d < min(140, 0.4 * want):
                    why("distance")
                    continue
                if any(g.dist(p, s) < 100 for k, p in enumerate((a, b)) for s in slot_pts if k not in forced):
                    why("near slot")
                    continue
                if any(g.dist(p, e) < FINGER_GAP for p in (a, b) for e in ends):
                    why("finger")
                    continue
                # Keep clear of the solved routes of the other ropes, so a replayed drag has room to pass.
                if any(g.path_point_dist(routes[j], p) < 95 for j in range(n) if j != i for k, p in enumerate((a, b)) if k not in forced):
                    why("near route")
                    continue
                if any(g.dist(p, an) < 80 for p in (a, b) for an in anchors):
                    continue
                path = zigzag(rng, a, b, want, rng.choice([2, 3, 4]))
                if path is None:
                    why("zigzag")
                    continue
                if any(g.path_point_dist(path, an) < 44 for an in anchors):
                    continue
                if any(g.path_point_dist(path, e) < 40 for e in ends):
                    continue
                made = (a, b, path)
                break
            if made is None:
                ok = False
                break
            ends += [made[0], made[1]]
            paths.append(made[2])
        if not ok:
            continue
        # Earlier ropes' pins must not sit on a later rope's body either.
        if any(g.path_point_dist(paths[j], ends[2 * i + e]) < 40 for i in range(n) for e in (0, 1) for j in range(n) if j != i):
            continue
        crossings = []
        for i in range(n):
            for j in range(i + 1, n):
                for h in g.path_crossings(paths[i], paths[j]):
                    crossings.append((i, j, h))
        if not start.get("twist", MIN_CROSS) <= len(crossings) <= MAX_CROSS:
            continue
        # Two crossings of one rope pair close together settle into fewer in the physics ("fragile" start).
        if any(a[0] == b[0] and a[1] == b[1] and g.dist(a[2], b[2]) < 45 for k, a in enumerate(crossings) for b in crossings[k + 1:]):
            continue
        return paths, crossings
    return None


def compose(spec, rng, level_id="cand"):
    """Level dict (plus meta) or None."""
    routes = solved_routes(spec)
    if routes is None:
        return None
    slots = layout_slots(spec)
    if slot_problems(slots, spec.get("anchors", [])):
        return None
    nums = rope_numbers(spec, routes, rng)
    weave = spec.get("start", {}).get("weave")
    built = make_weave(spec, routes, slots, nums, rng) if weave else make_start(spec, routes, slots, nums, rng)
    if built is None:
        return None
    paths, crossings = built
    n = len(spec["ropes"])
    rank = list(range(n))
    rng.shuffle(rank)  # which rope lies on top at a crossing: lower rank is on top
    ropes = []
    for i, r in enumerate(spec["ropes"]):
        length, path_len = nums[i]
        path = paths[i]
        if r.get("type") == "elastic":
            out_path = resample(path, max(4, round(path_len / 10.0) + 1))
        else:
            out_path = [[round(x, 1), round(y, 1)] for x, y in path]
        ropes.append({"color": r["color"], "length": round(length, 2), "pins": list(r.get("pins", ["standard", "standard"])),
                      "type": r.get("type", "normal"), "path": out_path})
    cross = []
    for cr in crossings:
        if weave:
            i, j, h, top_i = cr
            over, under = (i, j) if top_i else (j, i)
        else:
            i, j, h = cr
            over, under = (i, j) if rank[i] < rank[j] else (j, i)
        cross.append({"over": over, "under": under, "at": [round(h[0]), round(h[1])]})
    level = {
        "version": 2, "id": level_id, "seed": rng.randrange(1 << 30), "hand_edited": True, "generator": "designed",
        "difficulty": 0, "star_times": [60, 120],
        "slots": [{"color": c, "at": [round(p[0], 1), round(p[1], 1)]} for c, p in slots],
        "ropes": ropes, "crossings": cross, "solution": [],
        "anchors": [[round(p[0], 1), round(p[1], 1)] for p in spec.get("anchors", [])],
    }
    if any(r.get("loose") for r in spec["ropes"]):
        level["loose"] = True
    level["design"] = {"arch": spec.get("arch"), "tier": spec.get("tier", 0), "special": spec.get("special", "-"),
                       "weave": bool(weave), "bury": spec.get("start", {}).get("bury") is not None,
                       "squat": bool(spec.get("start", {}).get("squat")), "pre": spec.get("start", {}).get("pre") is not None,
                       "decoys": len(spec.get("extra_slots", [])), "any_pair": bool(spec.get("any_pair"))}
    return level, routes


def apply_layering(level, moves):
    """Early moves on top: at every start crossing the rope that the solution moves first lies over the other.
    Unwind keeps its twists; Post First needs 2+ crossings between wall and wrapper (a tangled start)."""
    if level["design"].get("weave"):
        return
    first = {}
    for i, mv in enumerate(moves):
        first.setdefault(mv[0] // 2, i)
    for c in level["crossings"]:
        a, b = c["over"], c["under"]
        early = a if first.get(a, 99) <= first.get(b, 99) else b
        c["over"], c["under"] = early, (b if early == a else a)


def to_waypoints(model, state, mv, style="walk"):
    """Finger path for a macro move: round the rope's own route, avoiding other pins on the way."""
    new = model.apply(state, mv)
    pos, modes, paths = new
    k, q, m = mv
    r, e = k // 2, k % 2
    start = state[0][k]
    # A held pin is as wide as a resting one (52 px), so it keeps 60 px from every other pin; the rope
    # trailing behind it still hooks the post, then tightens when the pin comes home.
    hold = 60.0
    others = [p for j, p in enumerate(pos) if j != k] + [tuple(a) for a in model.anchors]
    circles = [(p, hold) for p in others]
    wp = []
    if m == 2 and style != "direct":
        route = list(paths[r]) if e == 1 else list(paths[r])[::-1]
        # Walk the pin back beside the rope's fixed end first, then out along the final route, so the rope
        # trails along the route itself and can't hook a pin it only brushed on the way.
        fixed = route[0]
        nxt = route[1] if len(route) > 2 else route[-1]
        u = g.unit(g.sub(nxt, fixed))
        home = (fixed[0] + u[0] * (hold + 14), fixed[1] + u[1] * (hold + 14))
        if style == "walk" and g.dist(start, fixed) > hold + 30 and all(g.dist(home, c) > hold for c in others):
            wp.append(home)
        for v in route[1:-1]:
            for c in others:
                d = g.dist(v, c)
                if d < hold + 4:
                    u = g.unit(g.sub(v, c)) if d > 1 else (1.0, 0.0)
                    v = (c[0] + u[0] * (hold + 8), c[1] + u[1] * (hold + 8))
            wp.append(v)
    wp.append(q)
    out = []
    cur = start
    for w in wp:
        leg = g.route(cur, w, [(c, r_) for c, r_ in circles if g.dist(c, w) > 1 and g.dist(c, cur) > 1], [], None) if g.dist(cur, w) > 1 else [cur, w]
        out += list(leg[1:]) if leg else [w]
        cur = w
    cleaned = []
    for p in out:
        if not cleaned or g.dist(p, cleaned[-1]) > 3:
            cleaned.append(p)
    return [[round(x, 1), round(y, 1)] for x, y in cleaned]


def replay_line(level, model, moves, style="walk"):
    state = model.start_state()
    steps = []
    for mv in moves:
        k = mv[0]
        steps.append({"rope": k // 2, "end": "start" if k % 2 == 0 else "end", "path": to_waypoints(model, state, mv, style)})
        state = model.apply(state, mv)
    return steps
