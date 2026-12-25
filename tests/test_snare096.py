"""0.96, snares (game/tools/check_snare096.gd): a snare set on woodland or meadow and the refusals;
collected and set again (a broken one gives nothing back); the catch over days (about a rabbit a
snare every two or three days on good ground, none in winter); the 3x3's weighting, its own tile
likeliest; a catch left spoils or a fox has it; a dense line yields less (the Land's game pressure);
a live rabbit walking into one; hunting small game wants a sling or a bow in hand, for the player
and villagers; villagers' lines in the live day and the day step, made from a pole and a rope or
reeds; a reload mid-catch goes on the same; the designer's world (`FH_PLAYTEST_WORLD`, else the
newest pull under build/logs/phone above the checkout) sets lines over a skipped month and reloads
the same. The UI check: Do rows with icons, the map's picture, the inspector, and Help."""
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


def test_snare096():
    w = _world()
    code, out = tool("check_snare096", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out


def test_ui_snare096(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_snare096_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
