"""Everything the tools can say about one level: solver metrics, bots, pin necessity, start board, finger spacing."""
from . import geom as g
from .model import Model, metrics, necessity, FINGER_GAP


def score(m):
    """Difficulty score from docs/level-design.md section 5 (X, the declared decoys, is added by the caller)."""
    if not m.get("solved"):
        return 0.0
    return 3 * m["M"] + 10 * m["W"] + 20 * m["O"] + 8 * m.get("R", 0) + 15 * (m.get("Dmax", 1.0) - 1) + 15 * m["G"]


def solved_paths(level, moves=None):
    model = Model(level)
    if moves is None:
        moves, _ = model.solve(max_states=30000)
    if moves is None:
        return None, None
    state = model.start_state()
    for mv in moves:
        state = model.apply(state, mv)
    return model, [list(p) for p in state[2]]


def wraps_and_detour(level, paths):
    """R: ropes bent round a pin with at most 3% spare length. D: route / straight distance."""
    wraps, ratios = 0, []
    for rope, path in zip(level["ropes"], paths):
        straight = g.dist(path[0], path[-1])
        route = g.length(path)
        ratios.append(route / max(straight, 1.0))
        slack = rope["length"] / route if rope.get("type") != "elastic" else 1.0
        if len(path) > 2 and slack <= 1.03 + 1e-9:
            wraps += 1
    return wraps, max(ratios), sum(ratios) / len(ratios)


def analyze(level, bots=200, solve_cap=30000, with_necessity=True):
    model = Model(level)
    m = metrics(level, bots=bots, solve_cap=solve_cap)
    out = {"id": level.get("id"), "metrics": m}
    start = model.start_report()
    out["start"] = start
    out["spacing"] = round(model.spacing(), 1)
    out["spacing_ok"] = model.spacing() >= FINGER_GAP - 0.01
    if m.get("solved"):
        _, paths = solved_paths(level)
        wraps, dmax, dmean = wraps_and_detour(level, paths)
        m["R"], m["Dmax"], m["Dmean"] = wraps, round(dmax, 3), round(dmean, 3)
        out["paths"] = paths
    out["score"] = round(score(m), 1)
    out["necessity"] = necessity(level, solve_cap) if with_necessity else []
    return out
