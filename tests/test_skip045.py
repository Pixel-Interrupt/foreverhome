"""0.45, skipping ahead (0.80: the button and its screen are gone, the engine stays): the
commentary's window stays small, routine folded a line a season, arrivals dressed and under a roof, names never twice
(game/tools/check_skip045.gd)."""
from conftest import tool


def test_skip045():
    code, out = tool("check_skip045", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
