"""Post First: as Hook, but at the start the wall rope lies under the wrapper near the wall's pin, so the wall has to be
freed and seated before the wrap can work."""
from . import common as c
from . import hook

ARCH = "post_first"


def make(rng, tier, special=None):
    spec = hook.make(rng, tier)
    if spec is None:
        return None
    spec["arch"] = ARCH
    spec["start"] = {"bury": 0, "twist": 2}
    return spec
