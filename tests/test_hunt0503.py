"""0.50.3: hunting (a hurt boar charges, tougher; prey still flees; hunting's share of a shot;
200 seeded trials a cell as statistics) and attacking a person unprovoked (regard, bonds,
allies, news, kin grudges, a fight that ends) (game/tools/check_hunt0503.gd)."""
from conftest import tool


def test_hunt0503():
    code, out = tool("check_hunt0503", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
