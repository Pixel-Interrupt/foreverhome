"""Livestock (Slice 5): the village herd, buying a goat and leading it home, the pen,
milking, winter hunger and hay, wolves and pens, kids in spring, the day step, the tiers,
the AI, the Do sheet's reasons, slaughter, strays, saves, old worlds gaining the pen
(game/tools/check_livestock.gd). 0.79: products and young at the plain rate, animals that
feed themselves from the stores in every tier, and older worlds (the fixtures, and the
player's world when it is here: `FH_PLAYTEST_WORLD079`, else the newest
build/logs/phone/pull-*/world.json above the checkout) losing their manure, care and mucking."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD079")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_livestock():
    w = _playtest()
    code, out = tool("check_livestock", "--fixtures", str(ROOT / "fixtures" / "saves"),
                     *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 16, out
