"""Icon rows (0.39, piece U) on the real game screen, driven headless: what is worn and in
hand, what a store holds, what the ground gives, the trade table and the chore board as
icons; a tap on one shows its description; counts, damage, warmth and grade pips carried
(game/tools/check_ui_icons.gd)."""
from conftest import godot


def test_icon_rows(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/check_ui_icons.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
