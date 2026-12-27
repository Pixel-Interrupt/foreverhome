"""1.2 smaller fixes: writings used up, the coracle's cost, wounds by whom, wolves and feral herds, and
fishers', herders', and weavers' ways (game/tools/check_fixes120.gd)."""
from conftest import tool


def test_fixes120():
    code, out = tool("check_fixes120", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
