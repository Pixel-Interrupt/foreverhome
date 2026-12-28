"""1.3 the cartographer and maps on the watchtower: an explorer weighted by calligraphy writes and
posts maps; posted maps are shared sight for the village, read beside the tower, and never taken
down (game/tools/check_maps130.gd)."""
from conftest import tool


def test_maps130():
    code, out = tool("check_maps130", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
