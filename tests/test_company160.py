"""1.6: home is the people in it, and what the lonely do about it (game/sim/systems/company.gd,
game/tools/check_company160.gd; docs/BELONGING_160_PLAN.md)."""
from conftest import tool


def test_company160():
    code, out = tool("check_company160", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
