"""1.3 taming, fires, and felling: a stray held still for its taming, a stray dog tamed with patience,
charcoal at the smelter, firewood kept in the forge and the smelter for their fires, and no "+0" after a
bare round (game/tools/check_tame130.gd)."""
from conftest import tool


def test_tame130():
    code, out = tool("check_tame130", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
