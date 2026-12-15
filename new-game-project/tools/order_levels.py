"""Orders the level files by measured difficulty so the ladder rises steadily.

    python tools/order_levels.py <probe output file> [--apply]

The probe file is the PROBE lines printed by tools/difficulty_probe.gd. Without --apply this
only prints the new order. With --apply the files are renamed level_001..level_100 in
that order and each file's "id" and "difficulty" (1-10) are updated.
Score = 8*ropes + 5*crossings + 2*crossings the greedy bot left + 4*special pins + 8*elastic
ropes + 0.3*solution steps (capped at 36). Levels made by make_variant.py are kept away from
their source so a mirrored copy never sits next to the original.
"""
import json
import re
import sys
from pathlib import Path

LEVELS = Path(__file__).resolve().parent.parent / "levels"
MIN_GAP = 6  # ranks between a mirrored copy and its source


def score(row):
    _, ropes, crossings, steps, special, elastic, _, left, _ = row
    return 8 * ropes + 5 * crossings + 2 * left + 4 * special + 8 * elastic + 0.3 * min(steps, 36)


def main() -> None:
    rows = [list(map(int, l.split()[1:])) for l in open(sys.argv[1]) if l.startswith("PROBE")]
    scored = sorted(((score(r), r[0]) for r in rows))
    order = [n for _, n in scored]
    source = {}
    for n in order:
        gen = json.loads((LEVELS / ("level_%03d.json" % n)).read_text(encoding="utf-8")).get("generator", "")
        m = re.search(r"level_(\d+) mirrored", gen)
        if m:
            source[n] = int(m.group(1))
    # Push a copy later until it is MIN_GAP ranks from its source (stays in score order otherwise).
    for _ in range(200):
        moved = False
        for n, src in source.items():
            if src not in order:
                continue
            i, j = order.index(n), order.index(src)
            if abs(i - j) < MIN_GAP:
                order.remove(n)
                k = j + MIN_GAP if i >= j else max(j - MIN_GAP, 0)
                order.insert(min(k, len(order)), n)
                moved = True
        if not moved:
            break
    for rank, n in enumerate(order, 1):
        print("%3d <- level_%03d score %.0f%s" % (rank, n, dict((b, a) for a, b in scored)[n], " (copy of %d)" % source[n] if n in source else ""))
    if "--apply" not in sys.argv:
        return
    data = {n: json.loads((LEVELS / ("level_%03d.json" % n)).read_text(encoding="utf-8")) for n in order}
    for n in order:
        (LEVELS / ("level_%03d.json" % n)).unlink()
    for rank, n in enumerate(order, 1):
        d = data[n]
        d["id"] = "level_%03d" % rank
        d["difficulty"] = min(10, 1 + (rank - 1) * 10 // 100)
        (LEVELS / ("level_%03d.json" % rank)).write_text(json.dumps(d, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("renamed", len(order), "levels")


main()
