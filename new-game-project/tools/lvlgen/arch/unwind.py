"""Unwind: a wrap puzzle (a Chain) whose start is twisted: the ropes cross each other three or
more times, so the ropes must be freed in the right order before the wrap works."""
from . import chain, hook

ARCH = "unwind"


def make(rng, tier, special=None):
    spec = chain.make(rng, 1 if tier == 2 else 0)
    if spec is None:
        return None
    spec["arch"] = ARCH
    spec["start"] = dict(spec.get("start") or {}, twist=3 + (1 if tier >= 1 else 0))
    return spec
