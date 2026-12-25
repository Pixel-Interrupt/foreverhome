"""1.1 Hunting & Foraging, pieces 5-7: rabbit pelts into a fur hood and a pelt cloak, hazelnuts
in the autumn woods that keep through winter, and big game brought home warming the household
toward the hunter (game/tools/check_forage110.gd)."""
from conftest import tool


def test_forage110():
    code, out = tool("check_forage110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
