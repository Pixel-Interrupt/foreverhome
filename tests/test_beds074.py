"""Beds for couples (game/tools/check_beds074.gd).

Someone given a bed takes their partner's dwelling first when it has room; else leaves alone a bed
held for a partner (one per person at the home whose partner sleeps in that dwelling while they
sleep elsewhere or have none), falling back to a held bed rather than none; asked with no one, a
free bed is as it was. Once a day a couple sleeping in two dwellings at one home is brought under
one roof when a bed is free there, else by a swap with someone single in the partner's house (never the
player, never splitting a couple), else both in a third house. Someone with more than one partner gathers them into their own dwelling
as beds come free, and once gathered nobody moves again. The player's world (`FH_PLAYTEST_WORLD_BEDS074`, else
build/logs/phone/pull-1/world.json above the checkout): the player and their partner
come together at the day's turn."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_BEDS074")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_beds074():
    w = _world()
    code, out = tool("check_beds074", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 11, out
