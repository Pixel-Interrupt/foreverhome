"""1.5: seed gets better with tending over the years, and blight learns the crop it keeps landing on
(game/tools/check_seed150.gd)."""
from conftest import tool


def test_good_seed_and_blight_strains():
    code, out = tool("check_seed150", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
