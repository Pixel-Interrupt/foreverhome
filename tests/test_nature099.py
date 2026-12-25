"""0.99: a little of nature's unevenness in burning, growing, and tending (game/tools/check_nature099.gd)."""
from conftest import tool


def test_nature099():
    code, out = tool("check_nature099", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
