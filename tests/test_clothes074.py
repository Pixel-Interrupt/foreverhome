"""Villagers make clothes (game/tools/check_clothes074.gd; systems/tailoring.gd).

A household with the makings, the skill and the station makes the better garments (wool tunic,
quilted jerkin, wool cape, lined cloak, felt boots, mittens) for its own: winter's first, ahead of
the cold, the warmest for whoever is coldest, then everyday upgrades out of the plain clothes.
Spinning and weaving feed it; food and fuel come first; seed and fodder are kept; one each a slot
and a spare at most; the bubble, the hourly tier and the day step alike; the player's housemates
too; a garment on its way to its wearer survives a save. The player's world
(`FH_PLAYTEST_WORLD_CLOTHES074`, else build/logs/phone/pull-1/world.json above the
checkout) makes better garments within ten days of the day step."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_CLOTHES074")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_clothes074():
    w = _world()
    code, out = tool("check_clothes074", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 14, out
