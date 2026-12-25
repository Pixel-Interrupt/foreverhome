"""The lesson minigames (0.26): every skill but social has one, each plays through, and a
perfect round scores high where a hopeless one scores low (game/tools/check_minigames.gd)."""
from conftest import tool


def test_minigames():
    code, out = tool("check_minigames", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
