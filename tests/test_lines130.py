"""1.3: villagers' snare and fish-trap lines are as long as they pay (game/tools/check_lines130.gd)."""
from conftest import tool


def test_lines130():
    code, out = tool("check_lines130", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
