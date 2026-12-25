"""1.1: six small asks (game/tools/check_small110.gd): the player gives no unasked nightly lessons; a
chat counts as practising in a Social lesson; a lesson gives one to two levels at low levels, less as
levels rise, still well ahead of doing (the measurement is printed); villagers befriend a stray dog and
keep it fed; a young tree standing on forest gets forest floor under it, once, on load. (Partners
gathering under one roof is in test_beds074.)"""
from conftest import tool


def test_small110():
    code, out = tool("check_small110", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 5, out
