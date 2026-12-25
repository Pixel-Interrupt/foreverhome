"""0.90 witchfyre and join or stay: the caster glows and lights a little ground, cooks with no fire
at a little warmth a cooking, burns whoever strikes them in hand with no input; a villager who
knows it cooks on it in the wilds; it round-trips; a band's founding asks the player to join or
stay, unanswered they stay (game/tools/check_witch090.gd)."""
from conftest import tool


def test_witch090():
    code, out = tool("check_witch090", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
