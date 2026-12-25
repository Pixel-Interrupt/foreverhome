"""0.50 firewood: a pack silted with what the land gave (hay cut for an aim, no herd to feed)
never again stops a household feeding its fire, and the fire is fed from wood in any store
at home, in every tier (game/tools/check_fuel050.gd)."""
from conftest import tool


def test_fuel050():
    code, out = tool("check_fuel050", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
