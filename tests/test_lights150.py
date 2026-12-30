"""1.5: villagers put up lights and keep them lit (game/tools/check_lights150.gd)."""
from conftest import tool


def test_village_lights():
    code, out = tool("check_lights150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
