"""1.3: digging the ground out strikes coal seams about as often as ore, for the player, villages, and
the day step, and the coal feeds a village's smelt; a trade errand is asked of the village's head, the
player only when they head it (game/tools/check_seam130.gd)."""
from conftest import tool


def test_seam130():
    code, out = tool("check_seam130", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
