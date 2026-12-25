"""0.83.3 playtest fixes (game/tools/check_play0833.gd).

The watchtower's word says whose tower and which way they come, and stays on its map; far places'
ways in are said by the map's real gates; one let go with their home on another map walks to the
edge and crosses; a body buried where it lies gives up the grave begun elsewhere (its stone back),
a grave can be raised where they lie, and one nobody is left to raise is given up; a quarry stands
on stone or not at all; cooking, drying and smoking go in batches of up to four; Put away names the
store's place and says what has no room; who heads a place; Strike Out asks only of a real start.
The designer's pulls (build/logs/phone/pull-1 and -175732 above the checkout, or
`FH_PLAYTEST_PULLS`, a folder holding them) are skipped cleanly when absent."""
import os

from conftest import tool


def test_play0833():
    pulls = os.environ.get("FH_PLAYTEST_PULLS", "")
    code, out = tool("check_play0833", *(["--pulls", pulls] if pulls else []), timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out
