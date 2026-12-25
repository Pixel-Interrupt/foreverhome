"""0.56: one blow a strike, one method a round: a magic-stance fighter with a bow (player and
villager, warm enough for every bolt and running low), with friends about, tapping targets
mid-fight, warding, a fight ended and another begun, and the player's own Greyfell fight when his
world is on the machine (game/tools/check_stance056.gd)."""
from conftest import tool


def test_stance056():
    code, out = tool("check_stance056", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
