"""The 100-level plan from docs/level-design.md section 7: which kind of level goes where.

A kind is (archetype module, tier or None, special or None). Kinds named in the doc: coat = hang tier 0, which_nail = hang
tier 1, caught = float tier 0, float_order = float tier 1. Levels 1 and 2 are plain tangles (not in the doc's budget, so
Hook and Chain give one level each to make room)."""
import random

BREATHERS = [6, 12, 18, 24, 30, 36, 42, 49, 55, 62, 68, 75, 82, 88, 94]
INTRO = {"weight": 12, "screw": 18, "balloon": 24, "elastic": 36, "sticky": 49}

KIND = {  # name -> (module, tier or None)
    "plain": ("plain", None), "hook": ("hook", None), "chain": ("chain", None), "long_way": ("long_way", None),
    "decoy": ("decoy", None), "nest": ("nest", None), "lasso": ("lasso", None), "swap": ("swap", None),
    "squatter": ("squatter", None), "screw": ("screw", None), "post_first": ("post_first", None), "unwind": ("unwind", None),
    "coat": ("hang", (0, 2)), "which_nail": ("hang", 1), "caught": ("float", (0, 2)), "float_order": ("float", 1), "finale": ("finale", None),
}
BUDGET = {"plain": 2, "hook": 10, "chain": 10, "long_way": 9, "decoy": 8, "nest": 7, "lasso": 6, "swap": 5, "squatter": 5,
          "screw": 5, "post_first": 4, "unwind": 5, "coat": 4, "which_nail": 3, "caught": 4, "float_order": 3, "finale": 10}
# Positions the doc names.
PINNED = {1: "plain", 2: "plain", 3: "decoy", 4: "hook", 5: "long_way", 6: "hook", 7: "swap", 8: "decoy", 9: "long_way", 10: "post_first",
          11: "hook", 12: "coat", 13: "hook", 14: "coat", 15: "unwind", 16: "which_nail", 17: "chain", 18: "screw", 19: "chain",
          20: "nest", 21: "which_nail", 22: "lasso", 23: "decoy", 24: "caught", 25: "hook", 26: "caught", 27: "chain",
          28: "float_order", 29: "squatter", 30: "unwind", 31: "nest", 32: "lasso", 33: "swap", 34: "long_way", 35: "float_order",
          36: "hook", 37: "nest", 38: "chain", 39: "unwind", 40: "screw", 41: "lasso", 49: "hook"}
ELASTIC_OK = {"hook", "nest", "chain", "lasso", "long_way", "decoy"}
STICKY_OK = {"hook", "chain", "nest", "swap", "long_way", "lasso", "decoy"}


def plan(seed=1):
    """List of 100 dicts: pos, kind, special, breather. Remaining budget fills the unpinned positions."""
    rng = random.Random(seed)
    left = dict(BUDGET)
    slots = {}
    for p, k in PINNED.items():
        slots[p] = k
        left[k] -= 1
    # The finale takes most of 95-100 and a few peaks before them.
    for p in (95, 96, 97, 98, 99, 100, 83, 89, 78, 70):
        if left["finale"] > 0:
            slots[p] = "finale"
            left["finale"] -= 1
    free = [p for p in range(1, 101) if p not in slots]
    left.pop("finale")

    def mod(k):
        return KIND[k][0] if k else None

    def fill(i, counts):
        if i == len(free):
            return True
        p = free[i]
        kinds = [k for k, n in counts.items() if n > 0 and mod(k) != mod(slots.get(p - 1)) and mod(k) != mod(slots.get(p + 1))]
        rng.shuffle(kinds)
        kinds.sort(key=lambda k: -counts[k])  # biggest remaining budget first keeps the end feasible
        for k in kinds[:4]:
            slots[p] = k
            counts[k] -= 1
            if fill(i + 1, counts):
                return True
            counts[k] += 1
            del slots[p]
        return False
    if not fill(0, left):
        raise SystemExit("could not fill the curriculum")
    # Specials: elastic from 36 and sticky from 49, about a dozen each, never two on one level.
    special = {p: None for p in slots}
    special[36] = "elastic"
    special[49] = "sticky"
    for name, first, ok_kinds, want in (("elastic", 37, ELASTIC_OK, 11), ("sticky", 50, STICKY_OK, 11)):
        cands = [p for p in range(first, 101) if slots[p] in ok_kinds and special[p] is None and p not in BREATHERS]
        rng.shuffle(cands)
        for p in cands[:want]:
            special[p] = name
    return [{"pos": p, "kind": slots[p], "special": special[p], "breather": p in BREATHERS} for p in range(1, 101)]


def target_scores(lo, hi):
    """Sawtooth target for each position: the peak rises from lo to hi; a breather is ~68% of the peak before it and the
    score climbs back to the peak over the run to the next breather."""
    out = {}
    marks = [1] + BREATHERS + [101]
    for a, b in zip(marks, marks[1:]):
        for p in range(a, b):
            peak = lo + (hi - lo) * (min(p + (b - 1 - p), 100) / 100.0) ** 0.9
            frac = 0.68 if p == a and a in BREATHERS else 0.68 + 0.32 * (p - a) / max(1, (b - 1 - a))
            out[p] = peak * frac if a in BREATHERS else peak * (0.55 + 0.45 * (p - a) / max(1, b - 1 - a))
    return out
