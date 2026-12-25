"""Theft (0.22): another household's store is refused without `steal`, stealing seen and
unseen, what is kept for you, eating beside it, saves (game/tools/check_theft.gd)."""
from conftest import tool


def test_theft():
    code, out = tool("check_theft", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
