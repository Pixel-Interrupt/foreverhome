"""0.72.1: standing torches kept lit after dark (game/tools/check_torch0721.gd): from dusk to dawn
a torch that would not last the night is given a log, one a torch a night, by the household, in
the bubble, the hourly tier, the day step and a far village (tier 3), while the stores hold what
the hearths want; never by day, and the hearths first."""
from conftest import tool


def test_torch0721():
    code, out = tool("check_torch0721", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
