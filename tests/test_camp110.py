"""1.1 camp_no_border: tents, campfires, lean-tos, and other makeshift camp things grow no
village's ground or influence and make nobody a name for raising them
(game/tools/check_camp110.gd)."""
from conftest import tool


def test_camp110():
    code, out = tool("check_camp110", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
