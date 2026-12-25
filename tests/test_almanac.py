"""The almanac (0.28): what is carried and seen goes in the book once, it survives a save,
and everything there is to find has a name and a picture (game/tools/check_almanac.gd)."""
from conftest import tool


def test_almanac():
    code, out = tool("check_almanac", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
