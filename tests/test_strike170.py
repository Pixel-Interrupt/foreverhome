"""1.7 (game/tools/check_strike170.gd): strike_out_band. An oxcart loaded with food, whoever will come, and a village
founded on new land: who says yes, what stops it, whose children turn up, and the village left alone after."""
from conftest import tool


def test_strike170():
    code, out = tool("check_strike170", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
