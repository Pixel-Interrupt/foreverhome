"""0.66.1: Do hides an empty Here tab and opens on Craft when Here has nothing (game/tools/ui_do0661_check.gd),
on the real screen, headless."""
from conftest import godot


def test_ui_do0661(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_do0661_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
