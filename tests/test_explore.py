"""Exploring (0.40, piece E): sites in the wilds, the map that fills in, rumours of sites
(game/tools/check_explore.gd)."""
from conftest import tool


def test_explore():
    code, out = tool("check_explore", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
