"""0.46 building: raising a building to its better kind where it stands (a hut to a stone
house, a lean-to to a hut, wooden stores to stone, a marker to a headstone), by the player and
by households that are doing well; and the forge's plan learned, not known from birth, with
old worlds' smiths keeping it (game/tools/check_build046.gd)."""
from conftest import tool


def test_build046():
    code, out = tool("check_build046", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
