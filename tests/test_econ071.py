"""Pricing by need (0.71): food on the turn and food past what a household could eat before it
rots, diminishing returns unit by unit (and in a carrier's deal), second copies of plans, need
premiums from the household's own wants (a building, a herd short of feed, a change of food),
one rule for a villager and the player, and the reasons in words (game/tools/check_econ071.gd)."""
from conftest import tool


def test_econ071():
    code, out = tool("check_econ071", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
