"""Arms (0.42, piece A; game/tools/check_arms.gd): the bow, the shield, the iron cap, the axe as
a weapon; reach, stun, cleave and hands in a fight; armour by slot; the grip following the
stance; villagers making and taking what suits them; the smith's iron gear; the balance over
scripted fights (game/tools/duel_lib.gd)."""
from conftest import tool


def test_arms():
    code, out = tool("check_arms", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
