"""1.7 (battle_cries; game/tools/check_cries170.gd, view/battle_cries.gd): two or three of a clash of twelve shout for
their village, none in a brawl or at a wolf, and the world is the same for it."""
from conftest import tool


def test_cries170():
    code, out = tool("check_cries170", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
