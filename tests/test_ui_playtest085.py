"""0.85 playtest notes on the screen (game/tools/ui_playtest085_check.gd): a villager's glimmer
lights the night; a tap on a hut opens its chores though someone stands beside it; home reaches
its border; the sleep hint never says the doors are shut."""
from conftest import godot


def test_ui_playtest085(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_playtest085_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
