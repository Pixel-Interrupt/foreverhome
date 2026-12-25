"""0.77 Viking, bands grow teeth (game/tools/check_bands077.gd): what raiders take and in what order,
that bands wear it, tribute paid and refused (a head and the player), growing and shrinking, renown,
spending, the band's name and memory, the cap and the split, at most three bands, a far band's day,
a prepared household against an unprepared one, the storyteller's band, a skip, a save and a reload."""
from conftest import tool


def test_bands077():
    code, out = tool("check_bands077", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 19, out
