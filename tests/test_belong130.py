"""1.3: belonging hardens over long loneliness; the solitary trait (game/tools/check_belong130.gd)."""
from conftest import ROOT, tool


def test_belong130():
    code, out = tool("check_belong130", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
