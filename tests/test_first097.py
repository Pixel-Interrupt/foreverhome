"""0.97: the first place on a made map is a village like any other (game/tools/check_first097.gd):
a drawn kind, its site, layout, folk, and stores, with a name in its culture; nobody there knows
the player, no work is offered just for them, and the player arrives as a newcomer who joins it
(one of its people heads it); a reload is the same; the new-world card reads it like the other
villages and the screen suggests its name in its culture; the hand-made map's first place is as
it was."""
from conftest import tool


def test_first097():
    code, out = tool("check_first097", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out
