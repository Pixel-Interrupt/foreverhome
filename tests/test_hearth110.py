"""1.1 cook_shut_hut: nobody cooks or works at a hut's hearth whose door is shut to them; the Do
list shows the row with the reason (game/tools/check_hearth110.gd)."""
from conftest import tool


def test_hearth110():
    code, out = tool("check_hearth110", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
