"""1.3 (neighbour_traders): a trader from a far village in reach walks to the player's village, waits
by the store for the whole of the wait, awake, and walks home, instead of being settled at once from
tier 3; a thirsty one drinks near and comes back; a reload mid-wait carries on; other far rounds, and
the day step's, still settle at once (game/tools/check_traders130.gd). Again on the designer's world
(`FH_PLAYTEST_WORLD_TRADERS130`, else build/logs/phone/pull-1/world.json above the
checkout, a winter save where the trader never called) when it is here."""
import os
from pathlib import Path

import pytest

from conftest import ROOT, tool


def _pull():
    env = os.environ.get("FH_PLAYTEST_WORLD_TRADERS130")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_traders130():
    code, out = tool("check_traders130", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


def test_traders130_designers_world():
    w = _pull()
    if not w:
        pytest.skip("the designer's world isn't here")
    code, out = tool("check_traders130", "--playtest", w, timeout=900)
    assert code == 0 and "ALL PASS" in out, out
