"""1.5: greed, outcasts, rumours, and jealousy make bandits (game/tools/check_outlaws150.gd)."""
from conftest import tool


def test_outlaws():
    code, out = tool("check_outlaws150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
