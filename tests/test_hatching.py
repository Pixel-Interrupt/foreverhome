"""0.38 playtest: animal prices, kids, and hens hatching chicks from eggs in a nest (game/tools/check_hatching.gd)."""
from conftest import tool


def test_hatching():
    code, out = tool("check_hatching", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
