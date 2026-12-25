"""0.99: a stance's bolts paid by the hollow art, by foes first (game/tools/check_hollow099.gd)."""
from conftest import tool


def test_hollow099():
    code, out = tool("check_hollow099", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
