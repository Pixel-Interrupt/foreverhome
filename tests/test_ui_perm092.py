"""0.92 on the real screen (game/tools/ui_perm092_check.gd): Make it permanent on the band's sheet (a
second tap); the camp's Band sheet (the band's row, trips from camp with Tend, the camp's actions with
what can't be done in the red fold, the band); Join my band? on a Talk sheet; the band status button
and Band status at camp; Help's page."""
from conftest import godot


def test_ui_perm092(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_perm092_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert "SCRIPT ERROR" not in out, out
