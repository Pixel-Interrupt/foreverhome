"""1.2 help dreams, and the in-between pages on magic and on finding out more
(game/tools/check_dreams120.gd)."""
from conftest import tool


def test_dreams120():
    code, out = tool("check_dreams120", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
