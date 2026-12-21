"""Assemble levels 1-100 from proven candidate pools following lvlgen/curriculum.py.

    python tools/lvlgen_cli.py assemble LEVELS_DIR META_FILE POOL_DIR [POOL_DIR ...] [--seed N] [--archive-old]

Pool dirs hold cand_*.json (physics-proven, with a 'solution') and meta.json. Old levels are moved to levels_archive/
(never deleted) with --archive-old; afterwards files with hand_edited true and a generator other than 'designed2' survive
a re-assembly, as the older assembler promised."""
import glob
import json
import os
import shutil

from . import check_build, curriculum, rules

GENERATOR = "designed2"
CAPTIONS = {
    "weight": "Weight pins drop and hang from whatever they land on.",
    "balloon": "Balloon pins float up until something stops them.",
    "screw": "The screwed end never moves. Bring the other end to its slot.",
    "elastic": "Stretchy ropes pull longer, then spring back when let go.",
    "sticky": "Sticky pins cling to the nearest rope when you let go.",
}


def load_pool(dirs):
    pool = []
    unstable = {l.strip() for l in open(os.path.join(os.path.dirname(__file__), "unstable.txt")) if l.strip() and not l.startswith("#")}
    for d in dirs:
        mp = os.path.join(d, "meta.json")
        if not os.path.exists(mp):
            continue
        meta = json.load(open(mp))
        for name, m in meta.items():
            path = os.path.join(d, name + ".json")
            bad = [l for l, req in m.get("necessity", []) if not req and l.split()[0] not in check_build.WAIVED]
            if os.path.exists(path) and not bad and name not in unstable and not fragile(path):
                pool.append({"name": name, "path": path, "meta": m})
    return pool


def fragile(path):
    """True when two crossings of one rope pair sit within 45 px: the physics settles that start into fewer crossings."""
    cr = json.load(open(path))["crossings"]
    for i, a in enumerate(cr):
        for b in cr[i + 1:]:
            if {a["over"], a["under"]} == {b["over"], b["under"]} and (abs(a["at"][0] - b["at"][0]) ** 2 + abs(a["at"][1] - b["at"][1]) ** 2) ** 0.5 < 45:
                return True
    return False


def special_of(meta):
    s = meta.get("special", "-")
    return None if s in ("-", "", None) else s


def matches(entry, slot):
    mod, tier = curriculum.KIND[slot["kind"]]
    m = entry["meta"]
    if m["arch"] != mod or (tier is not None and m["tier"] not in (tier if isinstance(tier, tuple) else (tier,))):
        return False
    if mod in ("hang", "float") and m["tier"] == 2 and m["ropes"] != 4:
        return False  # made before tier 2 got its fourth rope
    sp = special_of(m)
    want = slot["special"]
    native = {"hang": "weight", "float": "balloon", "screw": "screw"}.get(mod)
    if native:
        return sp == native
    return sp == want


# Kinds whose generators do not yet produce proven levels are filled from these working archetypes (logged in the report).
FALLBACK = ["hook", "decoy", "long_way", "chain", "lasso", "screw", "plain"]


def fallback_match(entry, slot):
    m = entry["meta"]
    kind = slot["kind"]
    if kind in ("coat", "which_nail"):
        return m["arch"] == "hang" and special_of(m) == "weight" and (m["tier"] != 2 or m["ropes"] == 4)
    if kind in ("caught", "float_order"):
        return m["arch"] == "float" and special_of(m) == "balloon" and (m["tier"] != 2 or m["ropes"] == 4)
    if kind in ("screw", "plain"):
        return False
    pool = (["squatter", "nest"] + FALLBACK) if kind == "finale" else FALLBACK
    return m["arch"] in pool and m["arch"] != "plain" and special_of(m) == slot["special"]


def choose(pool, plan, seed=1):
    """Greedy pick per position; returns (chosen list of entries by position, missing slots)."""
    import random
    rng = random.Random(seed)
    scores = sorted(e["meta"]["score"] for e in pool if e["meta"]["score"] > 0)
    lo = scores[len(scores) // 10] if scores else 10.0
    hi = scores[-3] if len(scores) > 3 else 100.0
    target = curriculum.target_scores(lo, hi)
    used = set()
    chosen = {}
    missing = []
    sigs = []
    quota = {"pre": 0, "squat": 0}
    counts = {}
    by_pos = {s_["pos"]: s_ for s_ in plan}
    for slot in plan:
        p = slot["pos"]
        # The level before a breather must score above the breather's cheapest candidate, or nothing can follow it.
        nxt = by_pos.get(p + 1)
        floor = 0.0
        if nxt and nxt["breather"]:
            sc = [e["meta"]["score"] for e in pool if e["name"] not in used and matches(e, nxt)
                  and not (p + 1 in (12, 18, 24, 36, 49) and (e["meta"]["ropes"] > 3 or (p + 1 in (12, 24) and e["meta"]["tier"] != 0)))]
            floor = min(sc) + 1 if sc else 0.0
        recent = [(chosen[q]["meta"]["arch"], chosen[q]["meta"]["ropes"], special_of(chosen[q]["meta"])) for q in range(max(1, p - 4), p) if q in chosen]
        cands = []
        for use_native in (True, False):
            for e in pool:
                if e["name"] in used or not (matches(e, slot) if use_native else fallback_match(e, slot)):
                    continue
                m = e["meta"]
                if (m["arch"], m["ropes"], special_of(m)) in recent:
                    continue
                if p in (12, 18, 24, 36, 49) and (m["ropes"] > 3 or (p in (12, 24) and m["tier"] != 0)):
                    continue  # the level that introduces a special pin stays small and plain
                if m["score"] < floor:
                    continue
                if m["score"] > 85 and p < 95:
                    continue  # the finales sit at the end of the ladder
                if counts.get(m["arch"], 0) >= 15:
                    continue
                if slot["breather"] and p > 1 and p - 1 in chosen and m["score"] >= chosen[p - 1]["meta"]["score"]:
                    continue
                if m["arch"] != "plain" and chosen.get(p - 1) and chosen[p - 1]["meta"]["arch"] == m["arch"]:
                    continue
                d = m["design"]
                if d.get("squat") and quota["squat"] >= 14:
                    continue
                if d.get("pre") and quota["pre"] >= 4:
                    continue
                lv_sig = rules.shape_signature(json.load(open(e["path"])))
                if any(rules.same_shape(lv_sig, s) for s in sigs):
                    continue
                cands.append((abs(m["score"] - target[p]) + rng.uniform(0, 3), e, lv_sig))
            if cands:
                break
        if not cands:
            missing.append(slot)
            continue
        cands.sort(key=lambda c: c[0])
        _, e, sig = cands[0]
        chosen[p] = e
        e = dict(e, meta=dict(e["meta"], planned=slot["kind"]))
        chosen[p] = e
        used.add(e["name"])
        counts[e["meta"]["arch"]] = counts.get(e["meta"]["arch"], 0) + 1
        sigs.append(sig)
        d = e["meta"]["design"]
        quota["squat"] += 1 if d.get("squat") else 0
        quota["pre"] += 1 if d.get("pre") else 0
    return chosen, missing, target


def write_levels(levels_dir, meta_file, chosen, archive_old):
    os.makedirs(levels_dir, exist_ok=True)
    archive = os.path.join(os.path.dirname(levels_dir.rstrip("/\\")), "levels_archive")
    for f in sorted(glob.glob(os.path.join(levels_dir, "level_*.json"))):
        old = json.load(open(f))
        keep = old.get("hand_edited") and old.get("generator") != GENERATOR and not archive_old
        if keep:
            print("kept hand-edited", os.path.basename(f))
            continue
        os.makedirs(archive, exist_ok=True)
        shutil.move(f, os.path.join(archive, os.path.basename(f)))
    out_meta = {}
    seen = set()
    for p, e in sorted(chosen.items()):
        lv = json.load(open(e["path"]))
        lv.pop("variants", None)
        lv["id"] = "level_%03d" % p
        lv["generator"] = GENERATOR
        lv["hand_edited"] = False
        lv["difficulty"] = 1 + (p - 1) * 9 // 99
        three = round(20 + 0.7 * e["meta"]["score"])
        lv["star_times"] = [three, round(three * 2.2)]
        sp = special_of(e["meta"])
        if sp in CAPTIONS and sp not in seen:
            lv["caption"] = CAPTIONS[sp]  # shown until the first drag; the level that first uses a pin type
            seen.add(sp)
        json.dump(lv, open(os.path.join(levels_dir, "level_%03d.json" % p), "w"), indent="\t")
        m = dict(e["meta"])
        m["pos"] = p
        m["source"] = e["name"]
        out_meta["level_%03d" % p] = m
    json.dump(out_meta, open(meta_file, "w"), indent=1)
    return out_meta
