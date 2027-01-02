"""1.7 going to be healed (game/tools/check_cure170.gd, systems/cure.gd): serious illness and broken bones take a practised
healer; whoever has none at home goes to one they have heard of, pays or owes for it, stays until well, and comes home; the
caring treat those who can't pay and the greedy don't; people come to the player; and a save or a skip loses nobody."""
from conftest import tool


def test_cure170():
    code, out = tool("check_cure170", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
