"""1.3.2 (cold_shelter, cold_campfire): someone chilled through away from home goes in to a lit hearth, home
if they'd make it, by a fire, or builds a campfire of their own (game/tools/check_cold132.gd)."""
from conftest import tool


def test_cold132():
    code, out = tool("check_cold132", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
