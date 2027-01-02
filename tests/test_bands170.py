"""1.7 (game/tools/check_bands170.gd): days out with a band, and the walk home after, aren't thought idle at home, for
as long as the way home takes and no longer."""
from conftest import tool


def test_bands170():
    code, out = tool("check_bands170", timeout=1200)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
