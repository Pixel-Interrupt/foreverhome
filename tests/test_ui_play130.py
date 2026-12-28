"""1.3: the designer's playtest of 1.2.1 on the screen (game/tools/ui_play130_check.gd): names
centred over their heads, a new character's first-day page, and a villager's "What they need"."""
from conftest import godot


def test_ui_play130(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_play130_check.gd", "--", "--world-dir", str(tmp_path), "--help-dreams", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
