"""Abstract model of a level, solver, bots and checks (independent of any generator).

The model only knows what a level file says: slots, anchors, ropes (length, pin types, drawn start path)
and the pins' start positions. A state is where every pin sits plus how each rope was last laid:
  "start"  untouched, lying along its drawn start path
  "over"   dragged straight: the rope takes the shortest route round pins and may lie across other ropes
  "clear"  dragged with care: the shortest route round pins that also crosses no earlier rope
A board is solved when every pin sits in a slot of its own colour and no two ropes cross.
Moves: drag one pin to a slot or a parking spot, in either mode. Ropes cannot pass over a resting pin.
The model is a filter: the winning line it finds is replayed in the real physics (prove_levels.gd).
"""
import heapq
import itertools
import random

from . import geom as g

PARKING = [(110.0, 190.0), (610.0, 190.0), (110.0, 1070.0), (610.0, 1070.0), (110.0, 630.0), (610.0, 630.0)]
FINGER_GAP = 90.0
ELASTIC_MAX = 1.5


class Model:
    def __init__(self, level, parking=None, squat_targets=True):
        self.level = level
        self.slots = [(s["color"], tuple(s["at"])) for s in level["slots"]]
        self.anchors = [tuple(a) for a in level.get("anchors", [])]
        self.ropes = level["ropes"]
        self.n = len(self.ropes)
        self.parking = list(PARKING if parking is None else parking)
        self.start = []
        self.start_paths = []
        for r in self.ropes:
            path = [tuple(p) for p in r["path"]]
            self.start += [path[0], path[-1]]
            self.start_paths.append(path)
        self.pin_type = [r["pins"][e] for r in self.ropes for e in (0, 1)]
        self.pin_color = [r["color"] for r in self.ropes for _ in (0, 1)]
        self.cap = []
        for r in self.ropes:
            if r.get("type") == "elastic":
                path_len = g.length([tuple(p) for p in r["path"]])
                self.cap.append(r["length"] * ELASTIC_MAX if r["length"] > 0 else path_len)
            else:
                self.cap.append(r["length"] * 1.0005)
        self.cache = {}
        self.squat_targets = squat_targets

    # ---------- state: (pins, modes, paths) ----------
    def lay(self, pos, r, mode, paths, modes):
        """Route rope r from its pins' positions; None when it cannot reach."""
        a, b = pos[2 * r], pos[2 * r + 1]
        circles = [(p, g.PIN_CLEAR) for k, p in enumerate(pos) if k // 2 != r] + [(p, g.PIN_CLEAR) for p in self.anchors]
        walls = []
        if mode == 2:
            for q in range(self.n):
                if q != r and modes[q] != 0:
                    walls += g.segs(paths[q])
        key = (a, b, frozenset(circles), frozenset(walls), r)
        if key not in self.cache:
            res = g.route(a, b, circles, walls, self.cap[r])
            self.cache[key] = tuple(res) if res else None
        return self.cache[key]

    def crossings(self, paths):
        n = 0
        for i in range(self.n):
            for j in range(i + 1, self.n):
                n += len(g.path_crossings(paths[i], paths[j]))
        return n

    def seated(self, pos):
        """Per pin: the slot index it sits in, or -1."""
        out = []
        for p in pos:
            k = -1
            for i, (_, at) in enumerate(self.slots):
                if g.dist(p, at) < 6.0:
                    k = i
            out.append(k)
        return out

    def is_solved(self, state):
        pos, modes, paths = state
        if 0 in modes:
            return False
        seat = self.seated(pos)
        for k, s in enumerate(seat):
            if s < 0 or self.slots[s][0] != self.pin_color[k]:
                return False
        return self.crossings(paths) == 0

    def remaining(self, pos):
        seat = self.seated(pos)
        return sum(1 for k, s in enumerate(seat) if s < 0 or self.slots[s][0] != self.pin_color[k])

    def start_state(self):
        return (tuple(self.start), tuple(0 for _ in range(self.n)), tuple(tuple(p) for p in self.start_paths))

    def apply(self, state, mv):
        """The state after dragging pin k to q in mode m, or None when the rope cannot reach or is blocked."""
        pos, modes, paths = state
        k, q, m = mv
        r = k // 2
        old = pos[k]
        npos = pos[:k] + (q,) + pos[k + 1:]
        nmodes = modes[:r] + (m,) + modes[r + 1:]
        npaths = list(paths)
        path = self.lay(npos, r, m, npaths, nmodes)
        if path is None:
            return None
        npaths[r] = path
        # Ropes that were hugging the pin's old spot relax, and ropes lying where the pin lands are pushed round it.
        for o in range(self.n):
            if o == r or nmodes[o] == 0:
                continue
            if g.path_point_dist(paths[o], old) < g.PIN_CLEAR + 8 or g.path_point_dist(paths[o], q) < g.PIN_CLEAR - 2:
                path = self.lay(npos, o, nmodes[o], npaths, nmodes)
                if path is None:
                    return None
                npaths[o] = path
        return npos, nmodes, tuple(npaths)

    def targets(self, k, pos, extended):
        """Where pin k may be dropped: slots of its colour, and with `extended` other slots and parking spots
        (weights and balloons can't park mid-air)."""
        col = self.pin_color[k]
        out = [at for c, at in self.slots if c == col]
        if extended:
            out += [at for c, at in self.slots if c != col]
            t = self.pin_type[k]
            for p in self.parking:
                if t == "weight" and p[1] < 1000:
                    continue
                if t == "balloon" and p[1] > 300:
                    continue
                out.append(p)
        free = []
        for q in out:
            if q in free or g.dist(q, pos[k]) < 6.0:
                continue
            is_slot = any(g.dist(q, at) < 1.0 for _, at in self.slots)
            gap = g.SLOT_GAP if is_slot else FINGER_GAP
            if any(g.dist(q, p) < gap for j, p in enumerate(pos) if j != k):
                continue
            free.append(q)
        return free

    def successors(self, state, extended):
        pos = state[0]
        for k in range(2 * self.n):
            for q in self.targets(k, pos, extended):
                for m in (2, 1):
                    ns = self.apply(state, (k, q, m))
                    if ns is not None:
                        yield (k, q, m), ns

    # ---------- solver ----------
    def solve(self, state=None, max_states=30000, max_depth=14):
        """A* over macro moves. First with drops on own-colour slots only, then with parking spots and
        other colours' slots. Returns (moves, states expanded) or (None, expanded)."""
        total = 0
        for extended in (False, True):
            res, ex = self._astar(state or self.start_state(), extended, max_states, max_depth)
            total += ex
            if res is not None:
                return res, total
        return None, total

    def _astar(self, start, extended, max_states, max_depth):
        h = lambda st: self.remaining(st[0])
        tie = itertools.count(1)
        heap = [(h(start), 0, 0, start, ())]
        seen = {start: 0}
        expanded = 0
        while heap:
            f, negg, _, st, moves = heapq.heappop(heap)
            gc = -negg
            if seen.get(st, 1e9) < gc:
                continue
            if self.remaining(st[0]) == 0 and self.is_solved(st):
                return list(moves), expanded
            expanded += 1
            if expanded > max_states or gc >= max_depth:
                continue
            for mv, ns in self.successors(st, extended):
                ng = gc + 1
                if seen.get(ns, 1e9) <= ng:
                    continue
                seen[ns] = ng
                nh = h(ns)
                if nh == 0 and not self.is_solved(ns):
                    nh = 1
                heapq.heappush(heap, (ng + nh, -ng, next(tie), ns, moves + (mv,)))
        return None, expanded

    def trace(self, moves):
        """Per move: crossings after it and whether it unseated a pin that sat in a slot of its own colour."""
        state = self.start_state()
        out = []
        before = self.crossings(state[2])
        for mv in moves:
            k = mv[0]
            seat = self.seated(state[0])[k]
            was_good = seat >= 0 and self.slots[seat][0] == self.pin_color[k]
            state = self.apply(state, mv)
            c = self.crossings(state[2])
            out.append({"move": mv, "unseats": was_good, "crossings": c, "worse": was_good or c > before})
            before = c
        return out

    # ---------- bots ----------
    def run_bot(self, order_fn, rng=None, passes=2):
        state = self.start_state()
        for _ in range(passes):
            for k in order_fn(state[0]):
                pos = state[0]
                seat = self.seated(pos)[k]
                if seat >= 0 and self.slots[seat][0] == self.pin_color[k]:
                    continue
                opts = self.targets(k, pos, False)
                if not opts:
                    continue
                q = min(opts, key=lambda s: g.dist(s, pos[k])) if rng is None else rng.choice(opts)
                ns = self.apply(state, (k, q, 1))
                if ns is not None:
                    state = ns
        return self.remaining(state[0]) == 0 and self.is_solved(state)

    def greedy(self):
        return self.run_bot(lambda pos: sorted(range(2 * self.n), key=lambda k: (k // 2, k % 2)), None)

    def random_failure(self, runs=200, seed=1):
        rng = random.Random(seed)
        fails = 0
        for _ in range(runs):
            def order(pos):
                o = list(range(2 * self.n))
                rng.shuffle(o)
                return o
            if not self.run_bot(order, rng):
                fails += 1
        return fails / runs

    # ---------- reports ----------
    def start_report(self):
        """Ropes starting in their correct slot or a wrong slot (counted per pin)."""
        seat = self.seated(self.start_state()[0])
        right = sum(1 for k, s in enumerate(seat) if s >= 0 and self.slots[s][0] == self.pin_color[k])
        wrong = sum(1 for k, s in enumerate(seat) if s >= 0 and self.slots[s][0] != self.pin_color[k])
        nearest = min(g.dist(p, at) for p in self.start for _, at in self.slots)
        return {"correct": right, "wrong": wrong, "min_start_to_slot": nearest}

    def spacing(self, extra=()):
        """Smallest centre distance between pins of different ropes in the start board (and any `extra` spots)."""
        pts = [(k // 2, p) for k, p in enumerate(self.start)] + [(-1 - i, p) for i, p in enumerate(extra)]
        best = 1e9
        for (ra, a), (rb, b) in itertools.combinations(pts, 2):
            if ra != rb:
                best = min(best, g.dist(a, b))
        return best


def with_neutral(level, k):
    """The level with pin k's special type removed (fixed pins are anchors and are handled by `without_anchor`)."""
    import copy
    lv = copy.deepcopy(level)
    r, e = k // 2, k % 2
    lv["ropes"][r]["pins"][e] = "standard"
    return lv


def plain_rope(level, r):
    """Rope r as an ordinary rope of its rest length (an elastic rope that cannot stretch)."""
    import copy
    lv = copy.deepcopy(level)
    lv["ropes"][r]["type"] = "normal"
    return lv


def without_anchor(level, i):
    import copy
    lv = copy.deepcopy(level)
    del lv["anchors"][i]
    return lv


def necessity(level, solve_cap=20000):
    """For each special pin or rope: is it REQUIRED?  Plain stand-in is solved again.
    Enabling kinds (elastic, anchor, sticky): required when the plain stand-in is unsolvable or needs 2+ more moves,
    or a bot that failed now succeeds. Restricting kinds (weight, balloon): required when the plain version is
    solved in 2+ fewer moves, or the greedy bot solves it. Returns a list of (what, required, detail)."""
    base = Model(level)
    moves, _ = base.solve(max_states=solve_cap)
    base_n = len(moves) if moves is not None else None
    out = []

    def judge(label, variant, restricting):
        m = Model(variant)
        mv, _ = m.solve(max_states=solve_cap)
        n = len(mv) if mv is not None else None
        greedy = m.greedy()
        if restricting:
            req = (base_n is not None and n is not None and n <= base_n - 2) or greedy
        else:
            req = n is None or (base_n is not None and n >= base_n + 2) or (greedy and not base.greedy())
        out.append((label, bool(req), "moves %s -> %s, greedy %s" % (base_n, n, greedy)))
    for r, rope in enumerate(level["ropes"]):
        if rope.get("type") == "elastic":
            judge("elastic rope %d" % r, plain_rope(level, r), False)
        for e in (0, 1):
            t = rope["pins"][e]
            if t in ("weight", "balloon"):
                judge("%s pin %d.%d" % (t, r, e), with_neutral(level, 2 * r + e), True)
            elif t == "sticky":
                judge("sticky pin %d.%d" % (r, e), with_neutral(level, 2 * r + e), False)
    for i in range(len(level.get("anchors", []))):
        judge("anchor %d" % i, without_anchor(level, i), True)
    return out


def metrics(level, bots=200, solve_cap=30000):
    m = Model(level)
    moves, expanded = m.solve(max_states=solve_cap)
    res = {"solved": moves is not None, "expanded": expanded}
    pins = 2 * m.n
    if moves is None:
        return res
    trace = m.trace(moves)
    res["moves"] = len(moves)
    res["M"] = len(moves) - pins
    res["W"] = sum(1 for t in trace if t["worse"])
    # Order regret: of the obvious first moves, how many fail to bring the board closer to solved.
    start = m.start_state()
    bad = total = 0
    for k in range(pins):
        opts = m.targets(k, start[0], False)
        if not opts:
            continue
        q = min(opts, key=lambda s: g.dist(s, start[0][k]))
        ns = m.apply(start, (k, q, 1))
        if ns is None:
            continue
        total += 1
        rest, _ = m.solve(ns, max_states=4000, max_depth=len(moves))
        if rest is None or len(rest) + 1 > len(moves):
            bad += 1
    res["O"] = bad / total if total else 0.0
    res["greedy_solves"] = m.greedy()
    res["G"] = (m.random_failure(bots) * bots + (0 if m.greedy() else 1)) / (bots + 1)
    return res
