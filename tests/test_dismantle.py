"""Taking things down (0.23): a built thing dismantled from beside it, half its materials
back in a pile; not piles, full stores, beds, or other villages' things
(game/tools/check_dismantle.gd)."""
from conftest import tool


def test_dismantle():
    code, out = tool("check_dismantle", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
