"""0.95 (playtest: "Ylliel's mood bar seems to be stuck on HP"): the HUD's last chip is Mood for a
character made with Strength 9 and unhurt; HP only for Strength lost in a fight (`wounds`)
(game/tools/ui_mood095_check.gd)."""
from conftest import godot


def test_ui_mood095(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_mood095_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
