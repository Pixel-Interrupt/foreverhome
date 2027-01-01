"""1.6 (game/tools/check_stray160.gd, systems/companion.gd): a stray is taken in by the one shortest of company with no pet
of their own, in the player's own village too, once the player has had the first go at it or let a day go by; and by
nobody who has company enough."""
from conftest import tool


def test_stray160():
    code, out = tool("check_stray160", timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
