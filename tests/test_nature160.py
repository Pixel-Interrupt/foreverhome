"""1.6 (pick_your_traits): none, one, or two traits picked as a character is made, theirs for life, never two
opposites; a place left empty is earned by play, as before (game/tools/check_nature160.gd). The page itself is in
tools/ui_newworld051_check.gd (tests/test_newworld051.py)."""
from conftest import tool


def test_nature160():
    code, out = tool("check_nature160", timeout=300)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
