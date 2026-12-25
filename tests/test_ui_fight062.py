"""0.62 on the real screen, headless (game/tools/ui_fight062_check.gd); 0.80: in a fight the map's
own needs bar comes down over Fight/Pause, every need at its level, its last chip HP (bar and number)
with STR beside it; at HP 0 that chip is Strength's, in danger red; nothing past the screen's right
edge; out of the fight the needs bar is back up top."""
from conftest import godot


def test_fight062_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fight062_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
