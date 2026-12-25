"""The real game screen, driven headless the way a player uses it: tap a destination,
hold to run time, let go, sleep, open the menu (game/tools/ui_check.gd)."""
from conftest import godot


def test_playing_the_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out


def test_production_through_the_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_production_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
