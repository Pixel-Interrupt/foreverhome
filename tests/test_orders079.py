"""0.79: band orders (game/tools/check_orders079.gd, sim/systems/orders.gd). Follow me, feed
yourselves, make camp here, break camp, wait here, free time until called: given and refused; feeding
themselves from their packs and the land, never a store; a camp's tents and fire, the watch by turns
through the night (in the bubble and away), the watch rousing the camp and the player; tents back in
the packs on breaking camp and on following on; waiting and free time, then called back; an NPC
leader camping at nightfall and breaking camp at morning; tier 3 holding a band under orders and a
skip striking its camp; a save mid-order going on exactly."""
from conftest import tool


def test_orders079():
    code, out = tool("check_orders079", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out
