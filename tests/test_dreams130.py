"""1.3 help dreams (game/tools/check_dreams130.gd): the second twelve topics, each met by what meets it
(the almanac, the player's part in an event, how the player is this morning, or a screen opened), each
with its page, true to the game; finding goods only after Trading."""
from conftest import tool


def test_dreams130():
    code, out = tool("check_dreams130", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
