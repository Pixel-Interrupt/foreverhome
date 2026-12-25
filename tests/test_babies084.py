"""0.84: children at home (game/tools/check_babies084.gd; game/sim/systems/children.gd).

A child is born at home as an entity of its own kind and grows up there: a couple's chance by age
and spacing, no bed needed; the birth, its news and the player naming their own; a baby carried by
a parent and a child playing near home; fed from the household's stores and dying unfed; a youth's
lessons; coming of age into a person on the same entity; a save and load kept exactly; an orphan
taken in; never asked, petitioned or led alone, and going with their parents; the cost a child a
minute and a day. The player's world (`FH_PLAYTEST_WORLD_BABIES084`, else
build/logs/phone/pull-1/world.json above the checkout): the children raised away
come home on load and the world goes on."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_BABIES084")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_babies084():
    w = _world()
    code, out = tool("check_babies084", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 16, out   # the 16 scenarios (census is its own run)
