"""Finale: a long chain with a squatter start and a decoy slot, two or three archetypes on one board."""
from . import common as c
from . import chain

ARCH = "finale"


def make(rng, tier, special=None):
    spec = chain.make(rng, 1 + (1 if tier >= 1 else 0))
    if spec is None:
        return None
    spec["arch"] = ARCH
    n = len(spec["ropes"])
    spec["start"] = {"squat": (n - 1, tier % 2, 0)}
    return spec
