"""Villagers' own social lives (0.31): friendships, partners, lessons, children of partners,
the player asking a friend to be partners, witnesses to a broken word
(game/tools/check_fellowship.gd)."""
from conftest import tool


def test_fellowship():
    code, out = tool("check_fellowship", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
