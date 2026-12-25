"""0.54.2: Treat yourself on the Health sheet (game/tools/ui_self0542_check.gd)."""
from conftest import godot


def test_self0542_on_the_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_self0542_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
