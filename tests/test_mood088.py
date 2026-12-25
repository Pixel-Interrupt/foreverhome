"""0.88 "mood, pets, roads": needs well met lift mood past content and thriving learns faster; a fed
pet of one's own adds belonging once, the player and villagers alike; paths laid about home are a
little comfort and paving and a road to a neighbour a little draw; preserved food keeps as long as
it really would (game/tools/check_mood088.gd)."""
from conftest import tool


def test_mood088():
    code, out = tool("check_mood088", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
