"""1.6 the dead (game/tools/check_dead160.gd, systems/restless.gd): the buried come back as they were, with the
sort of weapon they fought with, for whoever they hated, else to the door of whom they loved; the game a village
takes past what breeds back is tallied, fades, sours the land a little, and rises on sour nights for whoever
hunted it; doors hold them for hours and gates bar them; no night takes a whole village; and it is alike near
the player, away, and after a reload."""
from conftest import tool


def test_dead160():
    code, out = tool("check_dead160", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
