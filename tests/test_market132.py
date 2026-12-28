"""1.3.2: a market on its day draws the villages in reach that have something to trade
(game/tools/check_market132.gd)."""
from conftest import tool


def test_market_day_draws():
    code, out = tool("check_market132", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
