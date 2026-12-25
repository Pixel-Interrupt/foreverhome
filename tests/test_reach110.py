"""1.1 reach_border: gathering reach follows the village's influence border, at least 20 tiles
from its ground, in every tier; the player is free (game/tools/check_reach110.gd)."""
from conftest import tool


def test_reach110():
    code, out = tool("check_reach110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
