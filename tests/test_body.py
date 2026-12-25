"""The body over a life (0.31): attributes set work pace, grow with use, wane with disuse,
fall with age; Willpower steadies the mind (game/tools/check_body.gd)."""
from conftest import tool


def test_body():
    code, out = tool("check_body", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
