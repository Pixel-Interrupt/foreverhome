"""World and time (M1): calendar, daylight, walking speed, routes, the trip to the
village, held time vs jumps, sleep (game/tools/check_sim.gd runs each scenario)."""
from conftest import tool


def test_world_and_time():
    code, out = tool("check_sim")
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 15, out
