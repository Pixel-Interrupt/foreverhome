"""0.54: saplings and berry bushes: a sapling taken from standing woods (not felled ground) and
cuttings from a thicket not picked bare, both wilting in a week; planted only on grass or meadow,
in spring or autumn; a young tree is woods in two years, a young bush a thicket in one bearing from
the summer after; a first winter's frost kills some; the ground kept through a save; villagers
plant in the bubble, away and in the day step; old worlds load (game/tools/check_saplings054.gd,
ui_saplings054_check.gd)."""
from conftest import ROOT, godot, tool


def test_saplings054():
    code, out = tool("check_saplings054", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


def test_saplings054_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_saplings054_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
