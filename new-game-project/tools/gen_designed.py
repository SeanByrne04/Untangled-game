#!/usr/bin/env python3
"""Designed-level generator: levels built around forced fixed pins (see docs/levels.md).

A scene is a few closed "barriers" (a short rope sitting in two slots, with a fixed pin touching
each end) and one or two "target" ropes that must get from a top slot to a bottom slot. The
board's win rule forbids crossings, so a target can only get past a barrier by going round one
of its fixed pins, and it is made just long enough to do that. Every level comes with its
solution and a list of shortcut attempts that must NOT solve it (checked by tools/prove_levels.gd).

    python tools/gen_designed.py OUT_DIR COUNT [SEED]

writes OUT_DIR/cand_NNN.json, OUT_DIR/proofs.json (shortcuts) and OUT_DIR/meta.json (difficulty
features). Slack, geometry and pin types are random; failures are filtered by the prover.
"""
import json
import math
import os
import random
import sys

POST = 52.5  # barrier end pin to its fixed pin: touching, so nothing slips between
HUG = 37.0   # how far a rope that wraps a fixed pin stays from its centre
ELASTIC_FIT = 1.35
AREA = (50.0, 130.0, 670.0, 1130.0)  # LevelData.SLOT_AREA as x0, y0, x1, y1
TARGET_COLORS = ["red", "blue", "orange"]
BARRIER_COLORS = ["green", "yellow", "purple", "orange", "blue"]


def sub(a, b): return (a[0] - b[0], a[1] - b[1])
def add(a, b): return (a[0] + b[0], a[1] + b[1])
def mul(a, k): return (a[0] * k, a[1] * k)
def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])
def length(path): return sum(dist(p, q) for p, q in zip(path, path[1:]))


def unit(a):
    n = math.hypot(*a)
    return (a[0] / n, a[1] / n)


def seg_point(p, a, b):
    """Distance from point p to segment ab."""
    ab, ap = sub(b, a), sub(p, a)
    t = max(0.0, min(1.0, (ap[0] * ab[0] + ap[1] * ab[1]) / max(ab[0] ** 2 + ab[1] ** 2, 1e-9)))
    return dist(p, add(a, mul(ab, t)))


def seg_hit(a, b, c, d):
    """Intersection point of segments ab and cd, or None."""
    r, s = sub(b, a), sub(d, c)
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-9:
        return None
    ca = sub(c, a)
    t = (ca[0] * s[1] - ca[1] * s[0]) / den
    u = (ca[0] * r[1] - ca[1] * r[0]) / den
    if 0 <= t <= 1 and 0 <= u <= 1:
        return add(a, mul(r, t))
    return None


def path_point_dist(path, p):
    return min(seg_point(p, a, b) for a, b in zip(path, path[1:]))


def intersections(p, q):
    found = []
    for a, b in zip(p, p[1:]):
        for c, d in zip(q, q[1:]):
            h = seg_hit(a, b, c, d)
            if h and all(dist(h, f) > 6 for f in found):
                found.append(h)
    return found


def min_path_gap(p, q):
    """Smallest distance between two polylines (vertex to segment is enough for taut routes)."""
    best = 1e9
    for a, b in zip(p, p[1:]):
        for c in q:
            best = min(best, seg_point(c, a, b))
    for c, d in zip(q, q[1:]):
        for a in p:
            best = min(best, seg_point(a, c, d))
    return best


def shortest_route(top, bottom, circles, walls):
    """Shortest taut route top -> bottom round `circles` ((centre, radius) each) that crosses no
    `walls` (segments): Dijkstra over the points of a visibility graph."""
    import heapq
    nodes = [top, bottom]
    for c, r in circles:
        for i in range(16):
            a = 2 * math.pi * i / 16
            nodes.append((c[0] + r * 1.02 * math.cos(a), c[1] + r * 1.02 * math.sin(a)))

    def clear(p, q):
        for c, r in circles:
            if seg_point(c, p, q) < r - 0.5:
                return False
        for a, b in walls:
            if seg_hit(p, q, a, b):
                return False
        return True
    best = {0: 0.0}
    prev = {}
    heap = [(0.0, 0)]
    while heap:
        d, i = heapq.heappop(heap)
        if i == 1:
            break
        if d > best.get(i, 1e18):
            continue
        for j in range(len(nodes)):
            if j == i:
                continue
            w = dist(nodes[i], nodes[j])
            if w > 1500 or d + w >= best.get(j, 1e18) or not clear(nodes[i], nodes[j]):
                continue
            best[j] = d + w
            prev[j] = i
            heapq.heappush(heap, (d + w, j))
    if 1 not in prev:
        return None
    route, k = [], 1
    while k != 0:
        route.append(nodes[k])
        k = prev[k]
    route.append(top)
    return route[::-1]


def make_scene(rng, nb, m, kinds):
    """Random geometry, or None when it doesn't fit."""
    top_y = rng.uniform(220, 260)
    bot_y = rng.uniform(1000, 1060)
    gap = rng.uniform(165, 180) if nb >= 4 else rng.uniform(170, 230) if nb == 3 else rng.uniform(190, 300)
    mid = (top_y + bot_y) / 2 + rng.uniform(-30, 30)
    ys = [mid + (k - (nb - 1) / 2) * gap for k in range(nb)]
    if ys[0] < top_y + 130 or ys[-1] > bot_y - 130:
        return None
    base = rng.uniform(300, 420)
    barriers = []
    for k in range(nb):
        half = rng.uniform(85, 180) if m == 1 else rng.uniform(140, 215)
        lo_c, hi_c = AREA[0] + POST + half + 4, AREA[2] - POST - half - 4
        if lo_c > hi_c:
            return None
        centre = min(max(base + rng.uniform(-50 if m == 1 else -20, 50 if m == 1 else 20), lo_c), hi_c)
        slope = rng.uniform(-0.22, 0.22) if "slant" in kinds else 0.0
        e1 = (centre - half, ys[k] - slope * half)
        e2 = (centre + half, ys[k] + slope * half)
        u = unit(sub(e2, e1))
        barriers.append({"ends": [e1, e2], "posts": [sub(e1, mul(u, POST)), add(e2, mul(u, POST))], "u": u})
    # Target columns: x values every barrier body covers (a margin keeps off the end pins).
    lo = max(b["ends"][0][0] for b in barriers) + 70
    hi = min(b["ends"][1][0] for b in barriers) - 70
    if hi - lo < 100 * (m - 1) + 20:
        return None
    xs = sorted(rng.uniform(lo, hi) for _ in range(m))
    if m > 1 and min(b - a for a, b in zip(xs, xs[1:])) < 100:
        return None
    targets = []
    for x in xs:
        targets.append({"top": (x + rng.uniform(-25, 25), top_y), "bottom": (x + rng.uniform(-40, 40), bot_y)})
    return {"barriers": barriers, "targets": targets}


def build(rng, idx, kinds, nb, m, slack_extra, only=None):
    scene = make_scene(rng, nb, m, kinds)
    if scene is None:
        return None
    barriers, targets = scene["barriers"], scene["targets"]
    elastic = "elastic" in kinds
    # Which post each target passes at each barrier (two targets take opposite posts).
    for t_i, t in enumerate(targets):
        if m == 1:
            t["sides"] = [rng.choice([0, 1]) for _ in barriers]
        else:
            t["sides"] = [t_i % 2] * len(barriers)
        circles = [(c, HUG) for b in barriers for c in b["ends"] + b["posts"]]
        t["circles"] = circles
        walls = []
        for b, side in zip(barriers, t["sides"]):
            walls.append(tuple(b["ends"]))
            other = 1 - side
            walls.append((b["posts"][other], add(b["posts"][other], mul(b["u"], 700 if other == 1 else -700))))
        t["route"] = shortest_route(t["top"], t["bottom"], circles, walls)
        if t["route"] is None:
            return None
    for a in range(len(targets)):
        for b in range(a + 1, len(targets)):
            if intersections(targets[a]["route"], targets[b]["route"]) or min_path_gap(targets[a]["route"], targets[b]["route"]) < 26:
                return None
    ropes, slots, crossings = [], [], []
    anchors = [p for b in barriers for p in b["posts"]]
    for t_i, t in enumerate(targets):
        route_len = length(t["route"])
        if elastic:
            ratio = rng.uniform(1.22, 1.36)  # route length / rest length (max stretch is 1.5)
            rest = route_len / ratio
            t["rest"], t["path_len"] = rest, rest * ELASTIC_FIT
            t["reach"] = rest * 1.45
        else:
            t["rest"] = t["path_len"] = route_len * (1.015 + slack_extra)
            t["reach"] = t["path_len"] * 0.99
    # Start paths: a zigzag whose length is the rope's length, crossing every barrier.
    for t_i, t in enumerate(targets):
        for _try in range(250):
            path = zigzag(rng, t["top"], t["bottom"], t["path_len"], rng.choice([5, 7, 9]) + nb)
            if path and start_ok(path, barriers, targets[:t_i]):
                t["path"] = path
                break
        else:
            return None
    types = ["normal"] * m
    if elastic:
        types = ["elastic"] * m
    pins = []
    for t_i in range(m):
        ends = ["standard", "standard"]
        for slot_end, kind in (("top", "weight_top"), ("top", "balloon_top"), ("bottom", "weight_bottom"),
                               ("bottom", "balloon_bottom"), ("top", "sticky_top"), ("bottom", "sticky_bottom")):
            if kind in kinds and (t_i == 0 or rng.random() < 0.5):
                ends[0 if slot_end == "top" else 1] = kind.split("_")[0]
        pins.append(ends)
    if only in ("weight", "balloon", "sticky"):
        pins = [[only, only] for _ in range(m)]  # a level for one pin type: every pin is that type
    names = TARGET_COLORS[:m]
    bnames = [c for c in BARRIER_COLORS if c not in names][:nb]
    for t_i, t in enumerate(targets):
        ropes.append(rope(names[t_i], t["path"], t["rest"], types[t_i], pins[t_i]))
        slots += [(names[t_i], t["top"]), (names[t_i], t["bottom"])]
    for b_i, b in enumerate(barriers):
        ropes.append(rope(bnames[b_i], list(b["ends"]), length(list(b["ends"])), "normal", [only, only] if only in ("weight", "balloon", "sticky") else ["standard", "standard"]))
        slots += [(bnames[b_i], b["ends"][0]), (bnames[b_i], b["ends"][1])]
    # Gap checks the level loader makes.
    for i, (_, a) in enumerate(slots):
        if not (AREA[0] <= a[0] <= AREA[2] and AREA[1] <= a[1] <= AREA[3]):
            return None
        for _, b in slots[i + 1:]:
            if dist(a, b) < 72.5:
                return None
    for p in anchors:
        if not (AREA[0] <= p[0] <= AREA[2] and AREA[1] <= p[1] <= AREA[3]):
            return None
        if any(dist(p, s) < 51.5 for _, s in slots):
            return None
    # Starting crossings: targets over barriers; between targets, the earlier rope on top.
    paths = [r["path"] for r in ropes]
    for i in range(len(ropes)):
        for j in range(i + 1, len(ropes)):
            hits = sorted(intersections(paths[i], paths[j]), key=lambda h: h[1])
            for n, at in enumerate(hits):
                # "twist": two targets start woven, taking turns on top.
                swap = "twist" in kinds and j < m and n % 2 == 1
                crossings.append({"over": j if swap else i, "under": i if swap else j, "at": [round(at[0]), round(at[1])]})
    if len(crossings) < nb:
        return None
    # Solution and the shortcuts that must fail.
    steps, shortcuts = [], []
    for t_i, t in enumerate(targets):
        wp = solution_waypoints(t, barriers, targets, t_i)
        if wp is None or not reachable(t, wp):
            return None
        steps.append([t_i, "end", [[round(x), round(y)] for x, y in wp]])
    shortcuts = make_shortcuts(targets, barriers, steps)
    level = {
        "version": 2, "id": "cand_%03d" % idx, "seed": idx, "hand_edited": True, "generator": "designed",
        "difficulty": 0, "star_times": [60, 120],
        "slots": [{"color": c, "at": [round(p[0], 1), round(p[1], 1)]} for c, p in slots],
        "ropes": ropes, "crossings": crossings,
        "solution": [{"rope": r, "end": e, "path": p} for r, e, p in steps],
        "anchors": [[round(p[0], 1), round(p[1], 1)] for p in anchors],
    }
    meta = {"only": only, "barriers": nb, "targets": m, "crossings": len(crossings), "kinds": sorted(kinds),
            "slack": round(t["path_len"] / length(t["route"]), 3), "route": round(length(targets[0]["route"]))}
    return level, shortcuts, meta


def rope(color, path, rest, kind, pins):
    out_path = [[round(x, 1), round(y, 1)] for x, y in path]
    if kind == "elastic":
        out_path = resample(path, round(rest * ELASTIC_FIT / 10.0) + 1)
    return {"color": color, "length": rest, "pins": pins, "type": kind, "path": out_path}


def resample(path, n):
    total, out = length(path), []
    for i in range(n):
        want, acc = total * i / (n - 1), 0.0
        for p, q in zip(path, path[1:]):
            d = dist(p, q)
            if acc + d >= want - 1e-9:
                t = (want - acc) / d if d else 0.0
                out.append([round(p[0] + (q[0] - p[0]) * t, 1), round(p[1] + (q[1] - p[1]) * t, 1)])
                break
            acc += d
    return out


def zigzag(rng, top, bottom, want, n):
    """A path top -> bottom, alternating left and right of the straight line, `want` long."""
    ts = [0.0] + sorted(rng.uniform(0.08, 0.92) for _ in range(n - 2)) + [1.0]
    if min(b - a for a, b in zip(ts, ts[1:])) < 0.05:
        return None
    sign = rng.choice([-1, 1])
    weights = [0.0] + [sign * (-1) ** i * rng.uniform(0.6, 1.4) for i in range(n - 2)] + [0.0]

    def make(a):
        return [(top[0] + (bottom[0] - top[0]) * t + a * w, top[1] + (bottom[1] - top[1]) * t) for t, w in zip(ts, weights)]
    if length(make(0.0)) > want:
        return None
    lo, hi = 0.0, 400.0
    for _ in range(50):
        mid = (lo + hi) / 2
        if length(make(mid)) < want:
            lo = mid
        else:
            hi = mid
    return make((lo + hi) / 2)


def start_ok(path, barriers, earlier):
    if any(not (30 <= x <= 690 and 110 <= y <= 1180) for x, y in path):
        return False
    for b in barriers:
        for post in b["posts"]:
            if path_point_dist(path, post) < 44:
                return False
        hits = intersections(path, b["ends"])
        if not hits:
            return False
        for h in hits:
            if min(dist(h, e) for e in b["ends"]) < 24:
                return False
        for e in b["ends"]:
            if path_point_dist(path, e) < 24:
                return False
    return True


def reachable(t, waypoints):
    """The dragged end never needs to be further from the top slot, along the rope, than the rope is long."""
    for w in waypoints:
        route = shortest_route(t["top"], w, t["circles"], [])
        if route is None or length(route) > t["reach"]:
            return False
    return True


def solution_waypoints(t, barriers, targets, t_i):
    """Drag the bottom end back above the first barrier, then out and round each fixed pin."""
    first = barriers[0]
    mid_x = (first["ends"][0][0] + first["ends"][1][0]) / 2
    pins = [e for b in barriers for e in b["ends"]] + [p for b in barriers for p in b["posts"]]
    out = None
    for dx in (0, -60, 60, -120, 120):
        cand = (mid_x + dx, min(e[1] for e in first["ends"]) - 110)
        if all(seg_point(p, t["bottom"], cand) > 58 for p in pins):
            out = cand
            break
    if out is None:
        return None
    wp = [out]
    for k, b in enumerate(barriers):
        side = t["sides"][k]
        o = mul(b["u"], -1 if side == 0 else 1)
        post = b["posts"][side]
        wp.append((post[0] + o[0] * 66, post[1] - 58))
        wp.append((post[0] + o[0] * 66, post[1] + 58))
    wp.append(t["bottom"])
    return wp


def make_shortcuts(targets, barriers, steps):
    """Dragging that must not solve the level. Each: [[rope, "start"|"end", waypoints], ...]."""
    m = len(targets)
    short = []
    bottoms = [[[round(t["bottom"][0]), round(t["bottom"][1])]] for t in targets]
    short.append([[i, "end", bottoms[i]] for i in range(m)])
    first = steps[0][2][0]
    short.append([[0, "end", [first, bottoms[0][0]]]])
    for skip in range(len(barriers)):
        if len(barriers) == 1:
            break
        wp = [steps[0][2][0]]
        for k in range(len(barriers)):
            if k != skip:
                wp += steps[0][2][1 + 2 * k:3 + 2 * k]
        wp.append(bottoms[0][0])
        short.append([[0, "end", wp]])
    # Move the first barrier out of the way, pull the target straight, put the barrier back.
    b0 = barriers[0]["ends"]
    away = [[[round(b0[0][0]), 1120]], [[round(b0[1][0]), 1120]]]
    back = [[[round(b0[0][0]), round(b0[0][1])]], [[round(b0[1][0]), round(b0[1][1])]]]
    base = m
    short.append([[base, "start", away[0]], [base, "end", away[1]], [0, "end", bottoms[0]],
                  [base, "start", back[0]], [base, "end", back[1]]])
    return short


def main():
    out = sys.argv[1]
    count = int(sys.argv[2])
    seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    only = sys.argv[4] if len(sys.argv) > 4 else None
    hard = only == "hard"  # many barriers, two targets
    if hard:
        only = None  # weight, balloon, sticky or elastic: a single-type level
    os.makedirs(out, exist_ok=True)
    rng = random.Random(seed)
    proofs, metas = {}, {}
    made, attempts = 0, 0
    while made < count and attempts < count * 400:
        attempts += 1
        nb = rng.choice([1, 2, 2, 3, 3, 3, 4, 4])
        m = rng.choice([1, 2, 2]) if nb <= 3 else rng.choice([1, 1, 2])
        if hard:
            nb, m = rng.choice([3, 3, 4]), 2
        kinds = set()
        if only == "elastic":
            kinds.add("elastic")
            m = 2
        if m == 2 and rng.random() < (0.7 if hard else 0.5): kinds.add("twist")
        if rng.random() < 0.3: kinds.add("slant")
        if only is None and rng.random() < 0.3: kinds.add("elastic")
        for k in () if only else ("weight_bottom", "weight_top", "balloon_top", "balloon_bottom", "sticky_top", "sticky_bottom"):
            if rng.random() < 0.08: kinds.add(k)
        built = build(rng, made + 1, kinds, nb, m, rng.choice([0.0, 0.0, 0.01, 0.025]), only)
        if built is None:
            continue
        level, shortcuts, meta = built
        made += 1
        name = level["id"]
        json.dump(level, open(os.path.join(out, name + ".json"), "w"), indent="\t")
        proofs[name], metas[name] = shortcuts, meta
    json.dump(proofs, open(os.path.join(out, "proofs.json"), "w"))
    json.dump(metas, open(os.path.join(out, "meta.json"), "w"), indent=1)
    print("made", made, "of", attempts, "attempts")


if __name__ == "__main__":
    main()
