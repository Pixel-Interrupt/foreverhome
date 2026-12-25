"""0.56: partners from far away: how far from home, asking a trader to stay, the chance as a
function of the world, settling in (well or badly), a partner gone home beyond the map and back,
apart too long it fades, letting go without blame, a partner's calls, villagers by the same
rule, the words, the help, and the player's Brida when their world is on the machine
(game/tools/check_partner056.gd)."""
from conftest import godot, tool


def test_partner056():
    code, out = tool("check_partner056", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_partner056_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_partner056_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
