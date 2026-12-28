"""1.3 Mercantile, the traders' half: market day, the carrying trade, trading partners, the
storehouse as warehouse, and goods left with a stall keeper to sell
(game/tools/check_mercantile130.gd)."""
from conftest import tool


def test_mercantile130():
    code, out = tool("check_mercantile130", timeout=1800)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
