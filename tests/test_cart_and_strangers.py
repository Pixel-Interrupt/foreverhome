"""0.38 playtest: handcart pace and strangers settling empty villages (game/tools/check_cart_and_strangers.gd)."""
from conftest import tool


def test_cart_and_strangers():
    code, out = tool("check_cart_and_strangers", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
