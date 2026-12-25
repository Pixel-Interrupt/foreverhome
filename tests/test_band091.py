"""0.91 snares and gathering bands (0.96: hunting small game needs a sling or a bow in hand, a snare
is made from a pole and a rope, set ones break now and then on a catch, households make their
lines' snares from their stores, and nobody hunts small game without a ranged weapon); an old
save keeps its snarers; a hunting band goes for deer and rabbits only and keeps near its leader;
forage and fish bands (game/tools/check_band091.gd)."""
from conftest import tool


def test_band091():
    code, out = tool("check_band091", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
