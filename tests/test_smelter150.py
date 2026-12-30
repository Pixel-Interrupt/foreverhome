"""1.5: a smelter kept fed grows hot and makes more iron (game/tools/check_smelter150.gd)."""
from conftest import tool


def test_a_fed_smelter_grows_hot():
    code, out = tool("check_smelter150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
