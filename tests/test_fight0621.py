"""0.62.1: in the fight with your household (game/tools/check_fight0621.gd). From the player's
day-235 export: the household fought a raiding band a few tiles from the player, who stood there.
Now the fight of the player's side within sight is theirs by their stance, as a villager's
(Defensive stands to and shoots what is in reach; Protect and Aggressive go in; Flee is left to
the player); a beast minding its own business is still left alone; `join_fight` puts them in it
on the stance's foe. Rebuilt on a fresh world, and on the player's export
(`FH_PLAYTEST_WORLD_FIGHT0621`, else build/logs/phone/export_fight0621.json above the checkout)
when it is on this machine."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _export():
    env = os.environ.get("FH_PLAYTEST_WORLD_FIGHT0621")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "export_fight0621.json"
        if p.exists():
            return str(p)
    return ""


def test_fight0621():
    w = _export()
    args = ["--playtest", w] if w else []
    code, out = tool("check_fight0621", *args, timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 11, out
