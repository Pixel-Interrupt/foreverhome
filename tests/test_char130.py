"""1.3: charcoal unattended: a loaded smelter chars its firewood by itself; charcoal is no fire's fuel (game/tools/check_char130.gd)."""
from conftest import ROOT, tool


def test_char130():
    code, out = tool("check_char130", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
