"""0.60 (playtest: "0 remaining but it just keeps going"): a craft's "N remaining" counts every
store of the player's beside them, as the work itself draws on them (game/tools/ui_craft060_check.gd)."""
from conftest import godot


def test_craft060_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_craft060_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
