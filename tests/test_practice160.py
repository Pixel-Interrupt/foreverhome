"""1.6 (game/tools/check_practice160.gd, systems/practice.gd): somebody practising a gathering picks what home is short of
before what it has plenty of; far from home they fill the pack before walking back, near it an armful will do; the
pick is the same after a save; and in a made world left alone the walks home from practice are fuller, or fewer."""
from conftest import tool


def test_practice160():
    code, out = tool("check_practice160", timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
