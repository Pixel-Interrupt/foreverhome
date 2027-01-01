"""1.6: what a village does together, and what its people take up (game/sim/systems/undertakings.gd and the
files beside it, game/tools/check_village160.gd; docs/PROJECTS_160_PLAN.md)."""
from conftest import tool


def test_village160():
    code, out = tool("check_village160", timeout=1500)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
