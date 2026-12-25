"""0.38 playtest: one food figure over every store at home; the soonest to spoil eaten
first, from whichever store it's in (game/tools/check_larder.gd)."""
from conftest import tool


def test_larder():
    code, out = tool("check_larder", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
