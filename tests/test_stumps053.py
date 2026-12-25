"""0.53: grubbing out stumps where a tree was felled (game/tools/check_stumps053.gd)."""
from conftest import tool


def test_stumps053():
    code, out = tool("check_stumps053", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
