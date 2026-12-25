"""0.74 playtest notes, the simulation's part (game/tools/check_notes074.gd).

"Lay X here" on a tree, a stump or a bush clears it first, as laying as you walk does (an axe for a
tree), then lays the path, one job; never for the villagers' chore. A tile's work, laid here or as
you walk, is kept when time stops and carried on by laying the same path there again, and across a
load. The player's world (`FH_PLAYTEST_WORLD_NOTES074`, else build/logs/phone/pull-1/
world.json above the checkout), run to the day's turn: the player and their partner under one roof."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_NOTES074")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_notes074():
    w = _world()
    code, out = tool("check_notes074", *(["--playtest", w] if w else []), timeout=3600)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out
