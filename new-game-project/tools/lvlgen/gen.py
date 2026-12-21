"""Candidate generation: archetype spec -> rejects -> level file -> model solve -> bots/necessity -> physics replay.

    python tools/lvlgen_cli.py gen ARCH TIER COUNT SEED OUT_DIR [special]
"""
import importlib
import json
import os
import random

from . import compose, geom as g, model, physics, report, rules

ARCHES = ["plain", "hook", "chain", "long_way", "nest", "lasso", "decoy", "squatter", "swap", "post_first", "unwind", "screw", "hang", "float_", "finale"]


def load(name):
    return importlib.import_module("lvlgen.arch." + name)


def apply_special(spec, special, rng):
    """Elastic: the last rope (a wrapper) stretches round. Sticky: one end of the last rope is a sticky pin."""
    if not special or special == "-":
        return True
    spec["special"] = special
    last = spec["ropes"][-1] if len(spec["ropes"]) < 3 else spec["ropes"][rng.randrange(1, len(spec["ropes"]))]
    if special == "elastic":
        if last.get("pins", ["standard"])[0] != "standard":
            return False
        last["type"] = "elastic"
        last["ratio"] = rng.uniform(1.22, 1.34)
    elif special == "sticky":
        pins = list(last.get("pins", ["standard", "standard"]))
        pins[rng.randrange(2)] = "sticky"
        last["pins"] = pins
    return True


def special_of(spec):
    kinds = set()
    for r in spec["ropes"]:
        for p in r.get("pins", []):
            if p != "standard":
                kinds.add(p)
        if r.get("type") == "elastic":
            kinds.add("elastic")
    if spec.get("anchors"):
        kinds.add("screw")
    return "+".join(sorted(kinds)) if kinds else "-"


def build(arch_name, tier, rng, special=None, index=0, stats=None):
    """One candidate (level dict with 'variants', meta) or None. `stats` counts rejection reasons."""
    def reject(why):
        if stats is not None:
            stats[why] = stats.get(why, 0) + 1
        return None
    arch = load(arch_name)
    spec = arch.make(rng, tier)
    if spec is None:
        return reject("make failed")
    if not apply_special(spec, special, rng):
        return reject("special not applicable")
    spec["special"] = special_of(spec)
    why = rules.spec_ok(spec, arch)
    if why:
        return reject(why)
    res = compose.compose(spec, rng, "cand_%s_%d_%03d" % (arch_name, tier, index))
    if res is None:
        return reject("compose failed")
    level, routes = res
    m = model.Model(level)
    moves, expanded = m.solve(max_states=12000, max_depth=10)
    if moves is None:
        return reject("model unsolved")
    if level["design"]["bury"] and not any({c["over"], c["under"]} == {0, 1} for c in level["crossings"]):
        return reject("no buried crossing")
    compose.apply_layering(level, moves)
    if level["design"]["weave"] and len(level["crossings"]) < 2:
        return reject("weave too small")
    # Bots: greedy and random-order drags must not just solve it.
    if m.greedy() and not getattr(arch, "EXEMPT_GREEDY", False):
        return reject("greedy solves")
    start = m.start_report()
    d = level["design"]
    if not d["pre"] and not d["squat"] and (start["correct"] or start["wrong"]):
        return reject("pre-seated start")
    if d["squat"] and start["wrong"] < 1:
        return reject("no squatter")
    if m.spacing() < model.FINGER_GAP - 0.01:
        return reject("finger spacing")
    level["variants"] = [compose.replay_line(level, m, moves, st) for st in ("walk", "route", "direct")]
    level["design"]["moves"] = len(moves)
    return level


def run(arch_name, tier, count, seed, out, special=None, workers=8, budget=4, quiet=False):
    """Make about `count` physically proven candidates in `out` (cand_*.json with a winning 'solution') and meta.json."""
    os.makedirs(out, exist_ok=True)
    rng = random.Random(seed)
    stats = {}
    made = []
    sigs = []
    attempts = 0
    want_model = count * budget
    while len(made) < want_model and attempts < want_model * 120:
        attempts += 1
        lv = build(arch_name, tier, rng, special, len(made), stats)
        if lv is None:
            continue
        sig = rules.signature(lv)
        if any(rules.similar(sig, s) for s in sigs):
            stats["similar to an earlier one"] = stats.get("similar to an earlier one", 0) + 1
            continue
        sigs.append(sig)
        made.append(lv)
    for lv in made:
        json.dump(lv, open(os.path.join(out, lv["id"] + ".json"), "w"), indent="\t")
    json.dump({}, open(os.path.join(out, "proofs.json"), "w"))
    res = physics.verify(out, workers) if made else {}
    meta = {}
    good = 0
    for lv in made:
        name = lv["id"]
        won = res.get(name + ".json")
        path = os.path.join(out, name + ".json")
        if won is None:
            os.remove(path)
            continue
        lv["solution"] = lv["variants"][won]
        del lv["variants"]
        json.dump(lv, open(path, "w"), indent="\t")
        good += 1
    # Metrics for the survivors.
    for lv in list(made):
        name = lv["id"]
        path = os.path.join(out, name + ".json")
        if not os.path.exists(path):
            continue
        rep = report.analyze(json.load(open(path)), bots=60)
        meta[name] = {"arch": arch_name, "tier": tier, "special": lv["design"].get("special", "-"), "ropes": len(lv["ropes"]),
                      "metrics": rep["metrics"], "score": rep["score"], "start": rep["start"], "spacing": rep["spacing"],
                      "necessity": [(a, b) for a, b, _ in rep["necessity"]], "design": lv["design"]}
    old = {}
    mp = os.path.join(out, "meta.json")
    if os.path.exists(mp):
        old = json.load(open(mp))
    old.update(meta)
    json.dump(old, open(mp, "w"), indent=1)
    if not quiet:
        print("%s tier %d: %d model-valid in %d attempts, %d pass physics; rejects: %s" % (arch_name, tier, len(made), attempts, good, stats))
    return good, len(made), stats


JOB_SECONDS = 150


def _job(args):
    import time
    arch_name, tier, special, seed, want, max_attempts = args
    rng = random.Random(seed)
    stats = {}
    out = []
    n = 0
    t0 = time.time()
    while len(out) < want and n < max_attempts and time.time() - t0 < JOB_SECONDS:
        n += 1
        lv = build(arch_name, tier, rng, special, seed * 1000 + len(out), stats)
        if lv is not None:
            lv["id"] = "cand_%s_%d_%s_%d_%d" % (arch_name, tier, (special or "x"), seed, len(out))
            out.append(lv)
    return arch_name, tier, special, out, stats, n


def pool(jobs, out, workers=10, verify_workers=8):
    """Run build jobs in parallel, drop near-duplicates, write the survivors to `out`, replay them in the physics
    (3 drag styles each) and keep the ones that solve, with the winning replay as their solution. Returns
    {name: meta}, and per-(arch, tier) counts."""
    import multiprocessing
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        if f.endswith(".json"):
            os.remove(os.path.join(out, f))
    with multiprocessing.Pool(workers) as p:
        results = list(p.imap_unordered(_job, jobs))
    sigs = {}
    made = []
    counts = {}
    for arch_name, tier, special, levels, stats, attempts in sorted(results, key=lambda r: (r[0], r[1], str(r[2]))):
        key = (arch_name, tier, special)
        c = counts.setdefault(key, {"model": 0, "physics": 0, "attempts": 0, "rejects": {}})
        c["attempts"] += attempts
        for k, v in stats.items():
            c["rejects"][k] = c["rejects"].get(k, 0) + v
        for lv in levels:
            sig = rules.signature(lv)
            if any(rules.similar(sig, s) for s in sigs.setdefault(arch_name, [])):
                c["rejects"]["similar"] = c["rejects"].get("similar", 0) + 1
                continue
            sigs[arch_name].append(sig)
            made.append((key, lv))
            c["model"] += 1
    for key, lv in made:
        json.dump(lv, open(os.path.join(out, lv["id"] + ".json"), "w"), indent="\t")
    json.dump({}, open(os.path.join(out, "proofs.json"), "w"))
    res = physics.verify(out, verify_workers) if made else {}
    meta = {}
    for key, lv in made:
        name = lv["id"]
        path = os.path.join(out, name + ".json")
        won = res.get(name + ".json")
        if won is None:
            os.remove(path)
            continue
        counts[key]["physics"] += 1
        lv["solution"] = lv["variants"][won]
        del lv["variants"]
        lv["design"]["variant"] = won
        json.dump(lv, open(path, "w"), indent="\t")
    # Metrics (a second pool: they are slow).
    names = [lv["id"] for _, lv in made if os.path.exists(os.path.join(out, lv["id"] + ".json"))]
    with multiprocessing.Pool(workers) as p:
        reps = p.map(_analyze, [os.path.join(out, n + ".json") for n in names])
    for n, rep in zip(names, reps):
        lv = json.load(open(os.path.join(out, n + ".json")))
        d = lv["design"]
        meta[n] = {"arch": d["arch"], "tier": d["tier"], "special": d["special"], "ropes": len(lv["ropes"]), "metrics": rep["metrics"],
                   "score": rep["score"], "start": rep["start"], "spacing": rep["spacing"],
                   "necessity": [(a, b) for a, b, _ in rep["necessity"]], "design": d}
    mp = os.path.join(out, "meta.json")
    json.dump(meta, open(mp, "w"), indent=1)
    return meta, counts


def _analyze(path):
    rep = report.analyze(json.load(open(path)), bots=60)
    rep.pop("paths", None)
    return rep
