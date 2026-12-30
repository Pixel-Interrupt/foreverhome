"""1.5: a village lays out its new fields by its way of life: rows, plots, or outside its first ground
(game/tools/check_planting150.gd)."""
from conftest import tool


def test_planting_styles():
    code, out = tool("check_planting150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
