"""1.3: a companion joins fights its keeper starts; Protect goes to a friend's help (game/tools/check_allies130.gd)."""
from conftest import tool


def test_allies130():
    code, out = tool("check_allies130", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
