"""1.6 (teaching_regard): what somebody thinks of whoever taught them something (game/tools/check_gratitude160.gd).
What the Talk sheet's rows say of it: tests/test_ui_adds086.py."""
from conftest import tool


def test_gratitude160():
    code, out = tool("check_gratitude160", timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
