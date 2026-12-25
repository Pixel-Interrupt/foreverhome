"""0.55 (D): the route grid is patched in place for every change underfoot (rock quarried to
rubble, woods cleared, bridges built and taken down, paths), never built again for it, and the
patched grid is the grid a whole build gives: point by point and route by route; another world
still in the old state builds its own, and a reload routes the same (game/tools/check_route055.gd)."""
from conftest import tool


def test_route055():
    code, out = tool("check_route055", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
