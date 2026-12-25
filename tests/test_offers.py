"""0.12's people notes: a night's sleep, calling people over, offers from the people around
you, the player's promises, torches (game/tools/check_offers.gd)."""
from conftest import tool


def test_offers():
    code, out = tool("check_offers", timeout=400)
    assert code == 0 and "ALL PASS" in out, out
