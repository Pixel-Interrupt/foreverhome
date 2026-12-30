"""1.5: spells and songs fail by dug-out ground (game/tools/check_scars150.gd)."""
from conftest import tool


def test_scarred_land():
    code, out = tool("check_scars150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
