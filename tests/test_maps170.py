"""1.7: a village uses its watchtower's maps, false rumours stop where the land is known, and a rumoured ruin can be
gone to (game/tools/check_maps170.gd)."""
from conftest import tool


def test_maps170():
    code, out = tool("check_maps170", timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
