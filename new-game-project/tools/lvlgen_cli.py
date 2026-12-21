#!/usr/bin/env python3
"""Level-generation tools. See docs/level-gen-log.md.

    python tools/lvlgen_cli.py fixtures            build, analyse and draw the three hand-made fixture levels
    python tools/lvlgen_cli.py analyze DIR         report metrics for every level in DIR (cand_*.json / level_*.json)
    python tools/lvlgen_cli.py sheet DIR OUT [N]   contact sheets of DIR, N levels per page (default 12)
"""
import glob
import json
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))
from lvlgen import compose, fixtures, report, sheet  # noqa: E402
from lvlgen.model import Model  # noqa: E402


def level_files(d):
    return sorted(glob.glob(os.path.join(d, "level_*.json")) + glob.glob(os.path.join(d, "cand_*.json")) + glob.glob(os.path.join(d, "fx_*.json")))


def label_for(level, rep, index):
    d = level.get("design", {})
    m = rep["metrics"]
    special = d.get("special", "-")
    line1 = "%s %s %s" % (index, d.get("arch", "?"), special)
    line2 = "ropes %d  M%s W%s O%.2f G%.2f R%s" % (len(level["ropes"]), m.get("M", "?"), m.get("W", "?"), m.get("O", 0), m.get("G", 0), m.get("R", "?"))
    line3 = "score %s  start %d/%d sp%d" % (rep["score"], rep["start"]["correct"], rep["start"]["wrong"], rep["spacing"])
    return "\n".join([line1, line2, line3])


def cmd_sheet(d, out, per_page=12, cols=4, reports=None):
    cells = []
    files = level_files(d)
    for i, f in enumerate(files):
        level = json.load(open(f))
        rep = (reports or {}).get(f) or report.analyze(level, bots=30, with_necessity=False)
        cells.append(sheet.cell(level, rep.get("paths"), label_for(level, rep, os.path.basename(f)[:-5])))
    pages = []
    for p in range(0, len(cells), per_page):
        path = "%s_%02d.png" % (out, p // per_page + 1)
        sheet.page(cells[p:p + per_page], cols, path)
        pages.append(path)
    return pages


def cmd_fixtures():
    out = os.path.join(os.path.dirname(__file__), "lvlgen", "fixture_levels")
    os.makedirs(out, exist_ok=True)
    for name, make in fixtures.ALL.items():
        rng = random.Random(3)
        spec = make()
        for _ in range(200):
            res = compose.compose(spec, rng, "fx_" + name)
            if res:
                break
        if not res:
            print(name, "compose failed")
            continue
        level, _ = res
        level["design"] = {"arch": spec["arch"], "special": "-"}
        model = Model(level)
        moves, _ = model.solve()
        level["solution"] = compose.replay_line(level, model, moves)
        json.dump(level, open(os.path.join(out, "fx_%s.json" % name), "w"), indent="\t")
        rep = report.analyze(level, bots=50)
        print(name, {k: v for k, v in rep.items() if k != "paths"})
    json.dump({}, open(os.path.join(out, "proofs.json"), "w"))
    print(cmd_sheet(out, os.path.join(out, "sheet")))


def cmd_agree(count, out, lo=None, hi=None):
    if lo is not None:
        compose.MIN_CROSS, compose.MAX_CROSS = lo, hi
    """Model vs physics: compose `count` start boards per fixture, solve in the model, write the dir for prove_levels.gd."""
    os.makedirs(out, exist_ok=True)
    k = 0
    for name, make in fixtures.ALL.items():
        for seed in range(count):
            rng = random.Random(100 + seed)
            spec = make()
            for _ in range(100):
                res = compose.compose(spec, rng, "fx_%s_%02d" % (name, seed))
                if res:
                    break
            if not res:
                continue
            level, _ = res
            model = Model(level)
            moves, _ = model.solve()
            if moves is None:
                print("model unsolved", name, seed)
                continue
            if os.environ.get("LAYER"):
                first = {}
                for i, mv in enumerate(moves):
                    first.setdefault(mv[0] // 2, i)
                for c in level["crossings"]:
                    a, b = c["over"], c["under"]
                    early = a if first.get(a, 99) < first.get(b, 99) else b
                    late = b if early == a else a
                    c["over"], c["under"] = (early, late) if os.environ["LAYER"] == "early_top" else (late, early)
            level["variants"] = [compose.replay_line(level, model, moves, st) for st in ("walk", "route", "direct")]
            json.dump(level, open(os.path.join(out, level["id"] + ".json"), "w"), indent="\t")
            k += 1
    json.dump({}, open(os.path.join(out, "proofs.json"), "w"))
    print("wrote", k)
    from lvlgen import physics
    res = physics.verify(out)
    wins = {}
    for v in res.values():
        wins[v] = wins.get(v, 0) + 1
    print("variant wins (None = none):", wins, "of", len(res))


def cmd_analyze(d):
    for f in level_files(d):
        level = json.load(open(f))
        rep = report.analyze(level, bots=100)
        m = rep["metrics"]
        print(os.path.basename(f), "solved" if m.get("solved") else "UNSOLVED", {k: m.get(k) for k in ("moves", "M", "W", "O", "G", "R", "Dmax")},
              "start", rep["start"], "spacing", rep["spacing"], "score", rep["score"], "need", [(n, r) for n, r, _ in rep["necessity"]])


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "fixtures":
        cmd_fixtures()
    elif cmd == "assemble":
        from lvlgen import assemble, curriculum, check_build
        args = [a for a in sys.argv[2:] if not a.startswith("--")]
        seed = int(next((a.split("=")[1] for a in sys.argv if a.startswith("--seed=")), "1"))
        pool = assemble.load_pool(args[2:])
        plan = curriculum.plan(seed)
        chosen, missing, target = assemble.choose(pool, plan, seed)
        print("pool", len(pool), "chosen", len(chosen), "missing", [(m["pos"], m["kind"], m["special"]) for m in missing])
        if not missing:
            assemble.write_levels(args[0], args[1], chosen, "--archive-old" in sys.argv)
            sys.exit(1 if check_build.check(args[0], args[1]) else 0)
        sys.exit(2)
    elif cmd == "check":
        from lvlgen import check_build
        sys.exit(1 if check_build.check(sys.argv[2], sys.argv[3]) else 0)
    elif cmd == "jobs":
        # jobs OUT SEEDBASE arch:tier:special:want:nseeds ...   (special "-" = none; tier "*" = 0,1,2)
        from lvlgen import gen
        out, base = sys.argv[2], int(sys.argv[3])
        jobs = []
        for spec in sys.argv[4:]:
            a, t, sp, want, ns = spec.split(":")
            for tier in ((0, 1, 2) if t == "*" else (int(t),)):
                for sd in range(int(ns)):
                    jobs.append((a, tier, None if sp == "-" else sp, base + 100 * tier + sd + 1, int(want), 400))
        meta, counts = gen.pool(jobs, out)
        for k, v in sorted(counts.items(), key=lambda kv: (kv[0][0], kv[0][1], str(kv[0][2]))):
            print(k, v["model"], "model-valid,", v["physics"], "pass physics,", v["attempts"], "attempts", dict(sorted(v["rejects"].items(), key=lambda x: -x[1])[:3]))
    elif cmd == "trial":
        from lvlgen import gen
        out = sys.argv[2]
        jobs = []
        for a in gen.ARCHES:
            for tier in (0, 1, 2):
                for sd in range(3):
                    jobs.append((a, tier, None, 100 * tier + sd + 1, 2, 120))
        meta, counts = gen.pool(jobs, out)
        for k, v in sorted(counts.items(), key=lambda kv: (kv[0][0], kv[0][1])):
            print(k, v["model"], "model-valid,", v["physics"], "pass physics,", v["attempts"], "attempts", dict(sorted(v["rejects"].items(), key=lambda x: -x[1])[:3]))
    elif cmd == "gen":
        from lvlgen import gen
        gen.run(sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]), sys.argv[6], sys.argv[7] if len(sys.argv) > 7 else None)
    elif cmd == "agree":
        cmd_agree(int(sys.argv[2]), sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else None, int(sys.argv[5]) if len(sys.argv) > 5 else None)
    elif cmd == "analyze":
        cmd_analyze(sys.argv[2])
    elif cmd == "sheet":
        print(cmd_sheet(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 12))
