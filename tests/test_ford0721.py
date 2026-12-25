"""Fords broken up for bridges (0.72.1): no bridge over a ford's stones, and the refusal says so;
breaking a ford tile yields stone and leaves the stream; then the bridge is planned, built and
walked; the save keeps the water; routes and spot lists learn it; a village bridges its own ford
only when about to, and is never cut off (game/tools/check_ford0721.gd)."""
from conftest import tool


def test_ford0721():
    code, out = tool("check_ford0721", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
