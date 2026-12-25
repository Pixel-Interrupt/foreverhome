"""0.86: the smaller items: grubbing spills to a pile, the minimap over the toasts, the hunting chore,
traders at the marketplace, shrines and the gods (game/tools/check_adds086.gd)."""
from conftest import tool


def test_adds086():
    code, out = tool("check_adds086", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
