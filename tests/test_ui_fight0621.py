"""0.62.1 on the real screen, headless (game/tools/ui_fight0621_check.gd): a housemate fighting a
raider within sight of the player, who isn't in it yet: the toggle says Fight, the strip shows, a
toast says who is fighting whom, the clock runs slowed; tapping Fight joins on the raider; the
fight near over, the toggle turns off and the top bar is back."""
from conftest import godot


def test_fight0621_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fight0621_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
