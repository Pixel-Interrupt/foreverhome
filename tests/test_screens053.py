"""0.53: the News sheet shows only what's new to you; a building says how to learn its plan (game/tools/ui_screens053_check.gd)."""
from conftest import godot


def test_screens053(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_screens053_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
