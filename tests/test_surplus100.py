"""1.0: villages beyond subsisting (game/sim/systems/surplus.gd; game/tools/check_surplus100.gd): a
household past enough food tapers its food gathering and laying by smoothly to nothing; pays from its
stores for a lesson in a skill the village lacks, walking to the teacher live; sends for the plan of a
station an aim wants and lays it out, and raises a hut when it knows how; trades its surplus food to
a neighbour short of it for what it lacks, at a worth both sides gain by; and the designer's world
(`FH_PLAYTEST_WORLD`, else skipped) puts its surplus to use with no new invariant problems."""
import os

import pytest

from conftest import tool


def test_surplus100():
    code, out = tool("check_surplus100", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 5, out


def test_surplus100_the_designers_world():
    w = os.environ.get("FH_PLAYTEST_WORLD", "")
    if not w or not os.path.exists(w):
        pytest.skip("FH_PLAYTEST_WORLD not set")
    code, out = tool("check_surplus100", "--only", "the_designers_world", "--playtest", w, timeout=3600)
    assert code == 0 and "ALL PASS" in out, out
    assert "PASS the_designers_world" in out, out
