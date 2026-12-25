"""0.63: armour counts to 3 at most, and the gear sheet says so when more is worn
(game/tools/ui_armour063_check.gd), on a new world."""
from conftest import godot


def test_armour063(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_armour063_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
