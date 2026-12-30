"""1.5: fine clothes help in dealings with people (game/tools/check_finery150.gd)."""
from conftest import tool


def test_fine_clothes():
    code, out = tool("check_finery150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
