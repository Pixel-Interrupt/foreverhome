"""1.1 thornwall: oaksingers sing standing trees into a wall that works as a palisade, and gates
in it; only from trees already standing; a tile at a time or as you walk; villagers close gaps in
their walls (game/tools/check_thorn110.gd)."""
from conftest import tool


def test_thorn110():
    code, out = tool("check_thorn110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
