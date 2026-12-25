"""0.94 parity: every non-resource item has a recipe, rope from flax, the lore writings copied;
villagers experiment with magic, poison out of a deep grudge, and take tents on overnight trips
(game/tools/check_parity094.gd)."""
from conftest import tool


def test_parity094():
    code, out = tool("check_parity094", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
