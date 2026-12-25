"""Clothes and gear (Slice 3): crafting weapons and capes, warmth, armour/weapon lookups,
hunting, and dressing for winter in both tiers (game/tools/check_clothes.gd)."""
from conftest import tool


def test_clothes():
    code, out = tool("check_clothes", timeout=400)
    assert code == 0 and "ALL PASS" in out, out
