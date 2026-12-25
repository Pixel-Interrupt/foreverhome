"""Building plans and skills to 100 (0.35) (game/tools/check_plans.gd)."""
from conftest import tool


def test_plans():
    code, out = tool("check_plans", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
