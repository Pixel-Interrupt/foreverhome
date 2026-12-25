"""0.49 doors: a dwelling is shut to anyone who doesn't live there unless regard, a friend, a
guests door or "Could I stay the night?" opens it; nobody steps in from outside or sleeps in
one, routes go round, walking out is always allowed, deserted places are open
(game/tools/check_doors049.gd)."""
from conftest import tool


def test_doors049():
    code, out = tool("check_doors049", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
