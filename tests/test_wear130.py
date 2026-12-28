"""1.3 (wear_on_card): tools, weapons, and shields wear through after a counted life, never by chance;
the count survives a save, and the card says how many uses are left (game/tools/check_wear130.gd)."""
from conftest import tool


def test_wear130():
    code, out = tool("check_wear130", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
