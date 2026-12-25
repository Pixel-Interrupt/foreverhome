"""0.47 wear and ruin: buildings wear over the years and are mended with a little of what built
them (by the player and by households, live and in the skip); untended they fall to ruin with a
chance of what they kept surviving; dead villages; ruins cleared at length for nothing
(game/tools/check_decay047.gd)."""
from conftest import tool


def test_decay047():
    code, out = tool("check_decay047", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
