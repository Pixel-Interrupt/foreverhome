"""1.5: a village's trader drives the oxcart when there's more to carry than a handcart holds
(game/tools/check_haulage150.gd)."""
from conftest import tool


def test_a_villages_trader_drives_the_oxcart():
    code, out = tool("check_haulage150", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
