"""0.44: bridges over water, a section a tile (game/tools/check_bridge044.gd)."""
from conftest import ROOT, tool


def test_bridge044():
    code, out = tool("check_bridge044", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
