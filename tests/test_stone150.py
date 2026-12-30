"""1.5: rubble is picked over twice and is plain ground, a ruin gives up a third of its stone to whoever
wants stone, and boots and gloves of hide and leather (game/tools/check_stone150.gd)."""
from conftest import tool


def test_stone_runs_out():
    code, out = tool("check_stone150", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
