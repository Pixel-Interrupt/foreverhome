"""1.3 the weavers: dyes (woad, madder, and weld; the dye vat; dyed things worth more, shown, and
esteemed), wall hangings (comfort at home, good to sell), and the weaving villages that grow, dye,
weave, and sell (game/tools/check_weavers130.gd)."""
from conftest import tool


def test_weavers130():
    code, out = tool("check_weavers130", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
