"""0.88: the store you stand on is the one Pack opens, before one beside you (game/tools/check_store088.gd)."""
from conftest import tool


def test_store088():
    code, out = tool("check_store088", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
