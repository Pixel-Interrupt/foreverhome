"""0.96: villagers chase ore tales (game/sim/systems/prospect.gd; game/tools/check_ore096.gd): a village
with a smith and no ore near hears a true tale, sends a prospector, learns the deposit, and its smith
digs there; a false tale is found out and dropped, and the word of it stops others; tier 3 and the
skip settle it by the numbers; never the player's household (the player may lead a Prospect band);
a reload mid-trip goes on the same; and the designer's newest world (`FH_PLAYTEST_WORLD`, else the
newest pull under build/logs/phone above the checkout) loads and runs two days."""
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


def test_ore096():
    w = _world()
    code, out = tool("check_ore096", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 6, out


def test_ore096_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ore096_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
