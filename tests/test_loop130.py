"""1.3: gear fetched to use is the finest at home, and nobody takes a thing out only to put it back (game/tools/check_loop130.gd)."""
from conftest import tool


def test_loop130():
    code, out = tool("check_loop130", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
