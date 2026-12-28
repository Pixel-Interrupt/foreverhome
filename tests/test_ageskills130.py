"""1.3: an older world's villagers are lifted once to their years' skills (game/tools/check_ageskills130.gd)."""
from conftest import tool


def test_ageskills130():
    code, out = tool("check_ageskills130", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
