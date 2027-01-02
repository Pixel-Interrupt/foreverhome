"""1.7 (game/tools/check_guards170.gd, systems/escort.gd): mercenaries far off send guards, asked after those near, for
the hours they walk at the same rate; and with nobody for hire, why."""
from conftest import tool


def test_guards170():
    code, out = tool("check_guards170", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
