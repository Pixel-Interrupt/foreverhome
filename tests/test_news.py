"""Word gets around (0.38): news people carry, how it travels, what it does, and the prices
people tell each other (game/tools/check_news.gd)."""
from conftest import tool


def test_news():
    code, out = tool("check_news", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
