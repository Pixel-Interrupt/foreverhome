"""The combat screen (slice 3) on the real game screen, driven headless: a wolf beside the
character brings up the stance bar, tapping it offers Attack, the buttons send stances,
the health chip and sheet, hits flash and toast, treatment, the story, the save
(game/tools/ui_combat_check.gd)."""
from conftest import godot


def test_combat_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_combat_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
