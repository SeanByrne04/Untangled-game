"""Makes a level from an existing one: mirrored left-to-right with its colours shuffled.

    python tools/make_variant.py <source level number> <new level number>

The board is 720 px wide, so x becomes 720 - x for every slot, rope point, crossing and
solution path. Colours are swapped one-to-one (rope colours and slot colours together), so
the puzzle is the same shape and the same difficulty. Mirrored physics is not guaranteed to
play out the same: always replay the result (tools/difficulty_probe.gd or the smoke test's
--all-levels) before keeping it. Never overwrites an existing file.
"""
import json
import random
import sys
from pathlib import Path

WIDTH = 720.0
PALETTE = ["red", "blue", "green", "yellow", "purple", "orange"]


def flip(point):
    return [round(WIDTH - point[0], 1), point[1]]


def main() -> None:
    src_n, dst_n = int(sys.argv[1]), int(sys.argv[2])
    levels = Path(__file__).resolve().parent.parent / "levels"
    dst = levels / ("level_%03d.json" % dst_n)
    if dst.exists():
        sys.exit("%s already exists" % dst.name)
    data = json.loads((levels / ("level_%03d.json" % src_n)).read_text(encoding="utf-8"))

    rng = random.Random(dst_n)
    shuffled = PALETTE[:]
    while shuffled == PALETTE:
        rng.shuffle(shuffled)
    colour = dict(zip(PALETTE, shuffled))

    data["id"] = "level_%03d" % dst_n
    data["hand_edited"] = False
    data["generator"] = "make_variant.py (level_%03d mirrored, colours shuffled)" % src_n
    for slot in data["slots"]:
        slot["color"] = colour[slot["color"]]
        slot["at"] = flip(slot["at"])
    for rope in data["ropes"]:
        rope["color"] = colour[rope["color"]]
        rope["path"] = [flip(p) for p in rope["path"]]
    for crossing in data["crossings"]:
        crossing["at"] = flip(crossing["at"])
    for step in data["solution"]:
        step["path"] = [flip(p) for p in step["path"]]
    for key in ("anchors",):
        if key in data:
            data[key] = [flip(p) if isinstance(p, list) else p for p in data[key]]
    dst.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("wrote", dst.name)


main()
