"""0.50.3 playtest (the simulation half): burying a carcass, Eat takes what will spoil first
from pack and store, animals bartered for, coin worth more and spears less to a household with
plenty, tired work slower, cooked meat, torches kept lit, animals led between pens
(game/tools/check_playtest0503.gd)."""
from conftest import tool


def test_playtest0503():
    code, out = tool("check_playtest0503", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
