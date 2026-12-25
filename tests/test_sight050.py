"""Who needs you, and being asked (0.50) (game/tools/check_sight050.gd, ui_sight050_check.gd)."""
from conftest import godot, tool


def test_sight050():
    code, out = tool("check_sight050", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out


def test_sight050_on_the_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_sight050_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
