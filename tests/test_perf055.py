"""0.55 (speed for a bigger world, the simulation's half): friendships from the opinions table,
the news by home, the claims board and who farms where kept while nothing they read changes,
each the same as the scan it replaced; and the night's work spread over the small hours, each
place's part at its own minute, once, the same after a reload mid-night
(game/tools/check_perf055.gd). That the exact changes changed nothing in the world is
check_perf046's and check_snap047's digests."""
from conftest import tool


def test_perf055():
    code, out = tool("check_perf055", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
