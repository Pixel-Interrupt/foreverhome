"""1.6 robbed on the road (game/tools/check_waylay160.gd, systems/waylay.gd): a band goes for a load when hunger or
greed makes it worth the fight; what is taken changes hands and nothing is made or lost; carriers give, run, or fight
by nature and the odds; the busy road is watched; word of it gets home and fades; and the player is asked by a card."""
from conftest import tool


def test_waylay160():
    code, out = tool("check_waylay160", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
