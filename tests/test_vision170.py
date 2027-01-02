"""1.7 (the designer's notes on the opening Visions): the village burning some three seconds in, the
shield wall a caravan's whose hurt are seen to, the explorer out in the snow and dressed for it,
Stonebarrow's smelter aglow, and the drystone walls ending in their posts (game/tools/check_vision170.gd).
On the screen: tests/test_ui_vision100.py."""
from conftest import tool


def test_vision170():
    code, out = tool("check_vision170", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
