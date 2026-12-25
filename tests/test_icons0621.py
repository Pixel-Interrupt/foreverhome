"""0.62.1: an icon for every item (game/tools/check_icons0621.gd): every item names an icon of its
own, each loads as the screen loads it, no two look alike (pixel for pixel, and on a coarse grid
so a faint recolour fails too), and the icons folder holds nothing no item uses."""
from conftest import tool


def test_icons0621():
    code, out = tool("check_icons0621")
    assert code == 0 and "ALL PASS" in out, out
