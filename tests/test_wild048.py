"""0.48: feral goats and hens out on the land, rabbits, boar and more deer, and the herd fed
from every store at home (game/tools/check_wild048.gd)."""
from conftest import tool


def test_wild048():
    code, out = tool("check_wild048", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
