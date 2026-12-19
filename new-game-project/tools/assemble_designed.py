#!/usr/bin/env python3
"""Builds the final level list from proven candidates (see docs/levels.md).

    python tools/assemble_designed.py LEVELS_DIR POOL_DIR[:RESULT_FILE] ... --single weight=DIR balloon=DIR ...

Levels 1-3 stay as they are. Level 4 introduces the fixed pin (the hand-made "post" level), 5 and
6 follow, and the single-type levels sit just after each pin type is introduced (weight 10,
balloon 20, elastic 30, sticky 40). The rest are the proven candidates, picked evenly across the
difficulty range and ordered by it, never using a pin type before its first level.
Each POOL_DIR has cand_*.json and meta.json; RESULT_FILE (the prover's output) lists which passed.
"""
import glob
import json
import os
import sys

FIRST_USE = {"weight": 10, "balloon": 20, "elastic": 30, "sticky": 40}
FIXED = {4: "level_000_2_post", 5: "level_000_3_closed", 6: "level_000_1_braid"}
CONSUMED = {name[len("level_"):] for name in FIXED.values()} | {"000_4_serpent", "000_5_stretch"}
SINGLE_AT ={"weight": 11, "balloon": 21, "elastic": 31, "sticky": 41}
TOTAL = 100
KEEP = 3


def score(meta):
    s = 14 * meta["barriers"] + 18 * (meta["targets"] - 1) + 2 * meta["crossings"] + 3 * ("slant" in meta["kinds"])
    s += 10 * ("elastic" in meta["kinds"]) + 4 * len([k for k in meta["kinds"] if k not in ("slant", "elastic", "twist")])
    s += 8 * ("twist" in meta["kinds"])
    if "elastic" not in meta["kinds"]:
        s += max(0.0, min(3.0, (1.03 - meta["slack"]) * 100))
    return s


def needs(meta):
    kinds = {k.split("_")[0] for k in meta["kinds"]} - {"slant", "twist"}
    if meta.get("only"):
        kinds.add(meta["only"])
    return max([FIRST_USE.get(k, 0) for k in kinds] + [0])


def passed(dir_spec):
    d, _, res = dir_spec.partition("::")
    ok = None
    if res:
        ok = {l.split()[1] for l in open(res) if l.startswith("PROVE") and l.split()[2] == "PASS"}
    meta = json.load(open(os.path.join(d, "meta.json")))
    out = []
    for name, m in meta.items():
        if ok is None or name in ok:
            out.append((os.path.join(d, name + ".json"), m))
    return out


def main():
    args = sys.argv[1:]
    levels = args[0]
    singles = {}
    pool_specs = []
    i = 1
    while i < len(args):
        if args[i] == "--single":
            for kv in args[i + 1:]:
                k, _, v = kv.partition("=")
                singles[k] = v
            break
        pool_specs.append(args[i])
        i += 1
    pool = [x for spec in pool_specs for x in passed(spec)]
    # The hand-made sample levels join the pool (they were proven by hand).
    for name, meta in (("level_000_4_serpent", {"barriers": 2, "targets": 1, "crossings": 2, "kinds": [], "slack": 1.02}),
                       ("level_000_5_stretch", {"barriers": 1, "targets": 1, "crossings": 1, "kinds": ["elastic"], "slack": 1.0})):
        pool.append((os.path.join(levels, name + ".json"), meta))
    chosen = {}
    for kind, spec in singles.items():
        best = sorted(passed(spec), key=lambda x: score(x[1]))
        if best:
            chosen[SINGLE_AT[kind]] = best[0]
    want = TOTAL - KEEP - len(FIXED) - len(chosen)
    pool.sort(key=lambda x: score(x[1]))
    if len(pool) > want:
        pool = [pool[round(k * (len(pool) - 1) / (want - 1))] for k in range(want)]
    positions = [p for p in range(KEEP + 1, TOTAL + 1) if p not in FIXED and p not in chosen]
    placed = dict(chosen)
    rest = list(pool)
    for p in positions:
        for item in rest:  # rest is sorted easiest first
            if needs(item[1]) <= p:
                placed[p] = item
                rest.remove(item)
                break
    if rest or len(placed) != len(positions) + len(chosen):
        sys.exit("could not place %d candidates (pool %d, positions %d)" % (len(rest), len(pool), len(positions)))
    # Write: read everything first, since some inputs live in LEVELS_DIR and are about to move.
    out = {}
    for p, (path, meta) in placed.items():
        out[p] = (json.load(open(path)), meta)
    for p, name in FIXED.items():
        out[p] = (json.load(open(os.path.join(levels, name + ".json"))), None)
    for f in glob.glob(os.path.join(levels, "level_*.json")):
        n = os.path.basename(f)[6:-5]
        if n.isdigit() and int(n) <= KEEP:
            continue
        # Levels saved by hand in the editor survive; earlier designed output and the hand-made
        # inputs read above are replaced.
        old = json.load(open(f))
        if old.get("hand_edited") and old.get("generator") != "designed" and n not in CONSUMED:
            print("kept hand-edited", os.path.basename(f))
            continue
        os.remove(f)
    for p in sorted(out):
        level, meta = out[p]
        s = score(meta) if meta else 6 + p
        level["id"] = "level_%03d" % p
        level["difficulty"] = 1 + (p - 1) * 9 // 99
        three = round(25 + 1.1 * s)
        level["star_times"] = [three, round(three * 2.2)]
        level["generator"] = "designed"
        json.dump(level, open(os.path.join(levels, "level_%03d.json" % p), "w"), indent="\t")
        print(p, round(s, 1), (meta or {}).get("kinds"), (meta or {}).get("barriers"), (meta or {}).get("targets"))


if __name__ == "__main__":
    main()
