"""0.96: Seek a teacher, a band trip for a taught skill nobody at home knows (game/sim/systems/seek.gd;
game/tools/check_seek096.gd, ui_seek096_check.gd): the skills and where; a player-led search (goes,
works, is taught, comes home, and no villager learns it from the leader unasked); asking round; a reload
mid-trip goes on the same; an NPC village with sick and no healer sends a seeker; far and skipped
seekers settled by the numbers; and the designer's newest world (`FH_PLAYTEST_WORLD`, else the newest
pull under build/logs/phone above the checkout): from home, Oaksinging is found at whoever teaches it (Wilmot of Sedgeham on the Ylliel world)."""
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


def test_seek096():
    w = _world()
    code, out = tool("check_seek096", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out


def test_seek096_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_seek096_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
