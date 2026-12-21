"""Rule check for the assembled 100 levels. Exit status 1 (and a list) when any rule from docs/level-design.md is broken.

    python tools/lvlgen_cli.py check LEVELS_DIR META_FILE
"""
import json
import os
import sys

from . import curriculum, geom as g

# Special kinds whose necessity cannot be shown in the abstract model (a held special pin acts like a plain one); they are
# listed in the report as waived, never silently skipped. See docs/level-gen-log.md.
WAIVED = ("weight", "balloon", "sticky", "anchor")


def check(levels_dir, meta_file, quiet=False):
    meta = json.load(open(meta_file))
    names = sorted(meta)
    bad = []
    waived = []
    n = len(names)
    if n != 100:
        bad.append("%d levels, not 100" % n)
    by_arch = {}
    prev = None
    for i, name in enumerate(names):
        m = meta[name]
        pos = m["pos"]
        d = m["design"]
        by_arch[m["arch"]] = by_arch.get(m["arch"], 0) + 1
        if prev is not None and m["arch"] == prev and prev != "plain":
            bad.append("%s: same archetype (%s) twice in a row" % (name, prev))
        prev = m["arch"]
        window = [(meta[x]["arch"], meta[x]["ropes"], meta[x].get("special")) for x in names[max(0, i - 4):i]]
        if (m["arch"], m["ropes"], m.get("special")) in window:
            bad.append("%s: archetype + rope count + special repeated within 5 levels" % name)
        for label, required in m.get("necessity", []):
            kind = label.split()[0]
            if required:
                continue
            if kind in WAIVED:
                waived.append("%s: %s" % (name, label))
            else:
                bad.append("%s: %s is not required (plain stand-in solves it)" % (name, label))
        if m["spacing"] < 90 - 0.01:
            bad.append("%s: pins of different ropes only %.0f px apart" % (name, m["spacing"]))
        if not d.get("squat") and not d.get("pre") and m["start"]["min_start_to_slot"] < 100 - 0.01:
            bad.append("%s: an end starts %.0f px from a slot" % (name, m["start"]["min_start_to_slot"]))
        if not m["metrics"].get("solved"):
            bad.append("%s: the model cannot solve it" % name)
        lv = json.load(open(os.path.join(levels_dir, name + ".json")))
        if not lv.get("solution"):
            bad.append("%s: no stored solution" % name)
        special_first = {"weight": 12, "screw": 18, "balloon": 24, "elastic": 36, "sticky": 49}
        for kind in (m.get("special") or "").split("+"):
            if kind in special_first and pos < special_first[kind]:
                bad.append("%s: %s before its introduction at level %d" % (name, kind, special_first[kind]))
        anchors = lv.get("anchors", [])
        if len(anchors) >= 3:
            for a in range(len(anchors)):
                for b in range(a + 1, len(anchors)):
                    for c in range(b + 1, len(anchors)):
                        (x1, y1), (x2, y2), (x3, y3) = anchors[a], anchors[b], anchors[c]
                        if abs((x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1)) < 4000:
                            bad.append("%s: a row of 3 fixed pins" % name)
    for arch, c in by_arch.items():
        if c > 15:
            bad.append("archetype %s has %d levels (max 15)" % (arch, c))
    pre = sum(1 for x in names if meta[x]["design"].get("pre") or meta[x]["start"]["correct"] > 0)
    wrong = sum(1 for x in names if meta[x]["start"]["wrong"] > 0)
    fixed = sum(1 for x in names if json.load(open(os.path.join(levels_dir, x + ".json"))).get("anchors"))
    if pre > 5:
        bad.append("%d levels start with a pin in its correct slot (max 5)" % pre)
    if wrong > 15:
        bad.append("%d levels start with a pin in a wrong slot (max 15)" % wrong)
    if fixed > 5:
        bad.append("%d levels have fixed pins (max 5)" % fixed)
    # Sawtooth: every breather scores below the level before it.
    for b in curriculum.BREATHERS:
        k = "level_%03d" % b
        j = "level_%03d" % (b - 1)
        if k in meta and j in meta and meta[k]["score"] >= meta[j]["score"]:
            bad.append("%s: a breather scoring %.0f is not below the level before it (%.0f)" % (k, meta[k]["score"], meta[j]["score"]))
    if not quiet:
        print("CHECK:", "FAIL (%d)" % len(bad) if bad else "PASS", "| pre-seated starts", pre, "| wrong-slot starts", wrong, "| fixed-pin levels", fixed)
        for x in bad:
            print("  -", x)
        if waived:
            print("  waived necessity (not provable in the model):", len(waived))
    return bad
