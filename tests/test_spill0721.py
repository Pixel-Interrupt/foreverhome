"""0.72.1: a full pack mid-work spills onto a pile (game/tools/check_spill0721.gd): felling goes on
round after round with what won't fit piled at the worker's feet, told once; a full pack still
can't start work; a villager's round spills the same; a slaughter keeps every drop; a pile at
home is tidied into the stores after its grace."""
from conftest import tool


def test_spill0721():
    code, out = tool("check_spill0721", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
