"""1.3: two go for wood and nobody stands at a bare hearth; own beds before a neighbour's fire (game/tools/check_hearth130.gd)."""
from conftest import tool


def test_hearth130():
    code, out = tool("check_hearth130", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
