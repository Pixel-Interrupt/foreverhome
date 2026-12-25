"""Trade (Slice 5): need-driven, scarcity-adjusted valuation, barter accepted or refused
with words, coin, the price rumour, a save round trip, an older world
(game/tools/check_trade.gd)."""
from conftest import ROOT, tool


def test_trade():
    code, out = tool("check_trade", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
