"""1.6 guards for hire (game/tools/check_escort160.gd, systems/escort.gd): a village hires when it stands to lose more
than the guards ask; they go for pay, esteem, or practice, and at least half stay home; half the pay before and half
after; they come, go along with the load, and go home; and a save or a skip in the middle loses nobody."""
from conftest import tool


def test_escort160():
    code, out = tool("check_escort160", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
