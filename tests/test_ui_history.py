"""The history screens (M6) on the real game screen, driven headless: the obituaries (empty,
then after a death), a person's story from the menu and the talk sheet, the homestead's
history (game/tools/ui_history_check.gd)."""
from conftest import godot


def test_history_screens(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_history_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
