"""1.6 (trench_palisade, walls_of_stone): the ditch before a wall, who digs one, and who builds in stone from the
start (game/tools/check_walls160.gd)."""
from conftest import tool


def test_walls160():
    code, out = tool("check_walls160", timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
