"""0.40 buildings: plan gating, the stores' rules and keeping, smokehouse, workshop, infirmary,
watchtower, villagers using and raising them, save round trip (game/tools/check_buildings.gd)."""
from conftest import tool


def test_buildings():
    code, out = tool("check_buildings", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
