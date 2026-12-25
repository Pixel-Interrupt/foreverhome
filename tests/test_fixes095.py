"""0.95, the designer's playtest notes: salting is always a full batch, for the player and villagers;
villagers take up again what they put down for a fight (every tier, the memory saved); the tend
drop on the map clears as time stops (game/tools/check_fixes095.gd, ui_tend095_check.gd). The Anvil's
warning before an employer's task is in check_combat095's Anvil scenario. The designer's newest
world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the checkout) loads,
a villager there drops a cart and takes it up again, and it round-trips."""
import os
from pathlib import Path

from conftest import ROOT, godot, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_fixes095():
    w = _world()
    code, out = tool("check_fixes095", *(["--playtest", w] if w else []), timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out


def test_tend_drop095_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_tend095_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
