"""Squatter: a Hook or Chain level where one pin starts in a slot of the wrong colour, in the way. It has to leave first."""
from . import common as c
from . import hook, chain

ARCH = "squatter"


def make(rng, tier, special=None):
    spec = (hook if rng.random() < 0.5 and tier < 2 else chain).make(rng, tier)
    if spec is None:
        return None
    spec["arch"] = ARCH
    # The last rope's second pin starts in the wall's first slot (a slot of another colour).
    n = len(spec["ropes"])
    spec["start"] = {"squat": (n - 1, 1, 0)}
    return spec
