"""1.3 the century's strain (century_strain): a village weighs its want to dig its ground out by
what it knows of its land (its readers, word carried, soured land anyone sees, and the strain its
standing spoil will hold the land at), continuously, so it eases off before the land is felt;
at rest it digs as before; the day step holds back the same; tending's numbers against spoil;
a reload goes on the same (game/tools/check_strain130.gd)."""
from conftest import tool


def test_strain130():
    code, out = tool("check_strain130", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
