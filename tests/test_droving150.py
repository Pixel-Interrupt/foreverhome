"""1.5: a village's spare animals are walked to a village that wants them, and sold there
(game/tools/check_droving150.gd)."""
from conftest import tool


def test_animals_driven_to_market():
    code, out = tool("check_droving150", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
