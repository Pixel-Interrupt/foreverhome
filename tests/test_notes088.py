"""0.88 playtest notes: an overloaded trader still trades; an omen close by is overhead (game/tools/check_notes088.gd)."""
from conftest import tool


def test_notes088():
    code, out = tool("check_notes088", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
