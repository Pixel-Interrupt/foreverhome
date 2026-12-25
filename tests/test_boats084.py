"""0.84 (boats): a longship lies north, south, east or west only; a single tile of water sticking
out is no fork; a made map's waters are one body; a boat crosses the map's edge with its crew and
hold; a band told to Take to the boats boards the boats near the player and follows the player's
boat, then steps ashore with them (game/tools/check_boats084.gd)."""
from conftest import tool


def test_boats084():
    code, out = tool("check_boats084", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
