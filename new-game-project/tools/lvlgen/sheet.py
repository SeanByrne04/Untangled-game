"""Contact sheets: every level as two small boards, the start board and the solved state, with a label.

    python tools/lvlgen_cli.py sheet DIR OUT_PREFIX [--per-page 12]
"""
from PIL import Image, ImageDraw

COLORS = {"red": "#e5484d", "blue": "#3e7bfa", "green": "#30a46c", "yellow": "#f5a524", "purple": "#8e4ec6", "orange": "#e5732a"}
SCALE = 0.22
W, H = int(720 * SCALE), int(1280 * SCALE)


def _pt(p):
    return (p[0] * SCALE, p[1] * SCALE)


def board(level, paths, pins, label_at=None):
    im = Image.new("RGB", (W, H), "#20232b")
    d = ImageDraw.Draw(im)
    for s in level["slots"]:
        x, y = _pt(s["at"])
        r = 26 * SCALE
        d.ellipse((x - r - 1, y - r - 1, x + r + 1, y + r + 1), outline=COLORS[s["color"]], width=2)
    for a in level.get("anchors", []):
        x, y = _pt(a)
        d.ellipse((x - 5, y - 5, x + 5, y + 5), fill="#000000", outline="#ffffff")
    for rope, path in zip(level["ropes"], paths):
        pts = [_pt(p) for p in path]
        d.line(pts, fill=COLORS[rope["color"]], width=4, joint="curve")
    for rope, (a, b) in zip(level["ropes"], pins):
        for k, p in enumerate((a, b)):
            x, y = _pt(p)
            r = 26 * SCALE
            t = rope["pins"][k]
            d.ellipse((x - r, y - r, x + r, y + r), fill=COLORS[rope["color"]], outline="#ffffff" if t == "standard" else "#000000", width=2)
            if t != "standard":
                d.text((x - 3, y - 5), t[0].upper(), fill="#000000")
    return im


def cell(level, solved_paths, label):
    start_paths = [[tuple(p) for p in r["path"]] for r in level["ropes"]]
    start_pins = [(p[0], p[-1]) for p in start_paths]
    solved_pins = [(p[0], p[-1]) for p in solved_paths] if solved_paths else start_pins
    left = board(level, start_paths, start_pins)
    right = board(level, solved_paths or start_paths, solved_pins)
    out = Image.new("RGB", (2 * W + 6, H + 44), "#101216")
    out.paste(left, (0, 44))
    out.paste(right, (W + 6, 44))
    d = ImageDraw.Draw(out)
    for i, line in enumerate(label.split("\n")[:3]):
        d.text((3, 2 + 11 * i), line, fill="#e8e8e8")
    return out


def page(cells, cols, out_path):
    cw, ch = cells[0].size
    rows = (len(cells) + cols - 1) // cols
    im = Image.new("RGB", (cols * (cw + 8), rows * (ch + 8)), "#000000")
    for i, c in enumerate(cells):
        im.paste(c, ((i % cols) * (cw + 8), (i // cols) * (ch + 8)))
    im.save(out_path)
