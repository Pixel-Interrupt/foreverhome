"""0.79: cheaper warmth (game/tools/check_warm079.gd): fires take a few days' wood a top-up,
villagers dress for the season as they wake, and armour for a band or a trip goes on and comes
off again with the seasonal outfit back."""
from conftest import tool


def test_warm079():
    code, out = tool("check_warm079", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
