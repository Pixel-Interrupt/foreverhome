"""0.86: villagers fetch stone themselves: every gatherer of a material (rubble too), no supply goal
with nothing in reach, a waiting plan lets the next be worked, the timber kind when no stone is to
be had, a buyer sent for stone, a plan given up after days unsupplied (game/tools/check_stone086.gd)."""
from conftest import tool


def test_stone086():
    code, out = tool("check_stone086", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
