"""1.1 social_minigame on the screen (game/tools/ui_skills110_check.gd): standing by at a Social
lesson, the HUD offers Practise, named for Social's game; it opens the game, and a round played is
Social lesson time."""
from conftest import godot


def test_ui_skills110(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_skills110_check.gd", "--",
                      "--world-dir", str(tmp_path), "--new-world", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
