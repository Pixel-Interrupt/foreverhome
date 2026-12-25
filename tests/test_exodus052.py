"""0.52: exodus (game/tools/check_exodus052.gd): a crowded village sheds a group, partners and
children together; it founds a village where a site is free (named, with a home, run by the tiers
and the day step, kept through a save), settles a place standing empty, or goes to the city when
nowhere is free; the player's household never leaves; an uncrowded world is left as it was. And on
the real screen (game/tools/ui_exodus052_check.gd): another village's exodus says nothing aloud,
the player's own village's is a notice and on the away card."""
from conftest import godot, tool


def test_exodus052():
    code, out = tool("check_exodus052", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_exodus052_notices(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_exodus052_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
