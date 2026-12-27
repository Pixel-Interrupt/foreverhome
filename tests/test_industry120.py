"""1.2 Industrial: tools and weapons wear out, steel, the smelter, wrecking the ground into spoil,
new seams, making to sell, villages' caravans to whoever pays most food, and work parties
(game/tools/check_industry120.gd)."""
from conftest import tool


def test_industry120():
    code, out = tool("check_industry120", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
