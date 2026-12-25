"""People move (0.28): to a place that provides much better, held by regard for those they
live with and for the player, rarely, with the reason recorded (game/tools/check_moving.gd)."""
from conftest import tool


def test_moving():
    code, out = tool("check_moving", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
