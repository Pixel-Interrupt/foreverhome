"""0.79: an aim says what it asks and how far along (game/tools/check_aim079.gd): every goal in the
data and every kind in GOAL_KINDS has a line; a wealth aim counts coin; a skill aim names the skill."""
from conftest import tool


def test_aim079():
    code, out = tool("check_aim079", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
