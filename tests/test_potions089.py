"""0.89 potions: a healing draught drunk by itself in a fight, healerless villages keep doses for
winter, a dose in hand treats later and shorter, bands carry remedies, remedies never spoil,
villagers carry a draught when danger is about (game/tools/check_potions089.gd)."""
from conftest import tool


def test_potions089():
    code, out = tool("check_potions089", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
