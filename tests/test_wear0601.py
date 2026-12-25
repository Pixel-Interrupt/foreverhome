"""0.60.1 (playtest: wear a hide cloak for its armour, carry fine wool cloaks to trade): the Pack
sheet chooses what is worn, and has no Spare group (game/tools/ui_wear0601_check.gd)."""
from conftest import godot


def test_wear0601_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_wear0601_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
