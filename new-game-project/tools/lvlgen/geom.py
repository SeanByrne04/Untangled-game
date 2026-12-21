"""Geometry helpers shared by the level generator, solver and checks (plain Python, no dependencies).

Rope routes are taut centre lines. A rope clears a pin by PIN_CLEAR (pin radius 26 plus half the rope
thickness 10, with a little margin) and clears another rope by ROPE_CLEAR.
"""
import heapq
import math

PIN_CLEAR = 37.0
ROPE_CLEAR = 26.0
SLOT_GAP = 72.0
AREA = (50.0, 130.0, 670.0, 1130.0)  # LevelData.SLOT_AREA as x0, y0, x1, y1
BOARD = (25.0, 100.0, 695.0, 1190.0)  # where a rope centre line may go


def sub(a, b): return (a[0] - b[0], a[1] - b[1])
def add(a, b): return (a[0] + b[0], a[1] + b[1])
def mul(a, k): return (a[0] * k, a[1] * k)
def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])
def length(path): return sum(dist(p, q) for p, q in zip(path, path[1:]))
def lerp(a, b, t): return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def unit(a):
    n = math.hypot(*a)
    return (a[0] / n, a[1] / n) if n > 1e-9 else (0.0, 0.0)


def seg_point(p, a, b):
    ab, ap = sub(b, a), sub(p, a)
    t = max(0.0, min(1.0, (ap[0] * ab[0] + ap[1] * ab[1]) / max(ab[0] ** 2 + ab[1] ** 2, 1e-9)))
    return dist(p, add(a, mul(ab, t)))


def seg_hit(a, b, c, d):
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


def segs(path):
    return list(zip(path, path[1:]))


def path_point_dist(path, p):
    return min(seg_point(p, a, b) for a, b in zip(path, path[1:]))


def path_crossings(p, q):
    """Distinct intersection points of two polylines."""
    found = []
    for a, b in zip(p, p[1:]):
        for c, d in zip(q, q[1:]):
            h = seg_hit(a, b, c, d)
            if h and all(dist(h, f) > 6 for f in found):
                found.append(h)
    return found


def min_path_gap(p, q):
    best = 1e9
    for a, b in zip(p, p[1:]):
        for c in q:
            best = min(best, seg_point(c, a, b))
    for c, d in zip(q, q[1:]):
        for a in p:
            best = min(best, seg_point(a, c, d))
    return best


def in_board(p):
    return BOARD[0] <= p[0] <= BOARD[2] and BOARD[1] <= p[1] <= BOARD[3]


def seg_gap(p, q, w0, w1):
    """Smallest distance between segments pq and w0w1 (0 when they cross)."""
    if seg_hit(p, q, w0, w1):
        return 0.0
    return min(seg_point(p, w0, w1), seg_point(q, w0, w1), seg_point(w0, p, q), seg_point(w1, p, q))


WALL_CLEAR = 25.0


def route(a, b, circles, walls, cap=None):
    """Shortest taut route a -> b round `circles` ((centre, radius) each) crossing no `walls`
    (segments). Dijkstra over a visibility graph. Returns the polyline, or None when there is none
    (or none no longer than `cap`). Only circles and walls that could lie on a route within `cap`
    are used, so a route is cheap even on a busy board."""
    straight = dist(a, b)
    limit = cap if cap is not None else straight * 3 + 400
    near = []
    for c, r in circles:
        if dist(a, c) + dist(c, b) <= limit + 2 * r:
            near.append((c, r))
    nwalls = [(p, q) for p, q in walls if seg_point(a, p, q) + seg_point(b, p, q) <= limit + 400 or True]
    nodes = [a, b]
    for c, r in near:
        for scale in (1.0, 2.0):
            for i in range(12):
                ang = 2 * math.pi * i / 12
                rr = r * scale / math.cos(math.pi / 12) * 1.003
                nodes.append((c[0] + rr * math.cos(ang), c[1] + rr * math.sin(ang)))
    # Nodes of a circle that lie inside another circle or off the board are useless.
    keep = [True] * len(nodes)
    for i in range(2, len(nodes)):
        if not in_board(nodes[i]) or any(dist(nodes[i], c) < r - 1.0 for c, r in near):
            keep[i] = False

    def clear(p, q):
        for c, r in near:
            if seg_point(c, p, q) < r - 0.6:
                return False
        for w0, w1 in nwalls:
            if seg_gap(p, q, w0, w1) < WALL_CLEAR:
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
            if j == i or not keep[j]:
                continue
            w = dist(nodes[i], nodes[j])
            nd = d + w
            if nd >= best.get(j, 1e18) or nd + dist(nodes[j], b) > limit + 1e-6:
                continue
            if not clear(nodes[i], nodes[j]):
                continue
            best[j] = nd
            prev[j] = i
            heapq.heappush(heap, (nd, j))
    if 1 not in prev:
        return None
    out, k = [], 1
    while k != 0:
        out.append(nodes[k])
        k = prev[k]
    out.append(a)
    return out[::-1]
