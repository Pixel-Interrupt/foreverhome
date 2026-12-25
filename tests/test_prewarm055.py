"""0.55 (F): the screen's groundwork lazily and near people first: the drink spots a square at a
time, the spot masks a block at a time, the masks read from the ground as the groundwork found it;
the same answers as the whole-map caches, and a world runs the same with it or without
(game/tools/check_prewarm055.gd)."""
from conftest import tool


def test_prewarm055():
    code, out = tool("check_prewarm055", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
