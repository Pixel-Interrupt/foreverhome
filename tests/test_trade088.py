"""0.88: neighbours trade for what they lack (food by the season, fuel, seed, arms, a plan's
material); the player's village asks before its stores move; a hungry neighbour calls at the
player's home without touching its stores (game/tools/check_trade088.gd)."""
from conftest import tool


def test_trade088():
    code, out = tool("check_trade088", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
