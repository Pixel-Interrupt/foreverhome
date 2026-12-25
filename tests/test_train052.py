"""0.52: training buildings and a proper bow: the training yard and the archery butts are
plan-gated for the player and villagers alike; plans come by study, teaching, reading, ruins
and traders; drilling grows the right skill at a craft's rate, safely; the butts want a ranged
weapon; lessons at the yard count more; an idle guard drills; a raided village wants a yard;
the longbow is crafted and hunts (game/tools/check_train052.gd)."""
from conftest import tool


def test_train052():
    code, out = tool("check_train052", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
