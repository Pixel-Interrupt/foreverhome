"""Safety and esteem (0.31+): the upper tiers of need (game/tools/check_standing.gd)."""
from conftest import tool


def test_standing():
    code, out = tool("check_standing", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
