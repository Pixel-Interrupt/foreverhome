"""0.58 on the screen: imbuing from the Magic tab, the price through a staff, the staff (and not
the shield) in hand, an idol beside the shield, a caster's writing read, Help
(game/tools/ui_arms058_check.gd)."""
from conftest import godot


def test_ui_arms058(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_arms058_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
