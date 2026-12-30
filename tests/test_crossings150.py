"""1.5: a village bridges the stream that keeps its carts from a village it trades with
(game/tools/check_crossings150.gd)."""
from conftest import tool


def test_a_village_bridges_the_stream_in_its_way():
    code, out = tool("check_crossings150", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
