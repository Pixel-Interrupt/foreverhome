"""0.43, fighting and tools (game/tools/check_fight043.gd): ranged weapons give way at arm's
length and come back once clear; Defensive gives ground still striking; methods fall back
magic -> ranged -> melee; the knife dresses game and helps at the reeds and snares; the Do rows
point to felling with an axe; the gear's notes; villagers with axes and knives, and spare
spears back to the store."""
from conftest import tool


def test_fight043():
    code, out = tool("check_fight043", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
