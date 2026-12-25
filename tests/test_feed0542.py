"""0.54.2: the herd's feed in figures: days of feed put by beside the food days, grazing till
winter, the winter's want and shortfall per kind (seed reserve kept back, the young counted,
what is left of a winter under way), the board's short against the fodder job's, the season
card agreeing with the board (game/tools/check_feed0542.gd, ui_feed0542_check.gd)."""
from conftest import godot, tool


def test_feed0542():
    code, out = tool("check_feed0542", timeout=300)
    assert code == 0 and "ALL PASS" in out, out


def test_feed0542_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_feed0542_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
