"""0.45, graves and families: bodies laid to rest under headstones or wooden markers, households
burying their dead in rows in a burial ground (live, in the day step, in old worlds), graves
carried and set down, the family tree, and a fugitive taken in who never left
(game/tools/check_grave045.gd)."""
from conftest import tool


def test_grave045():
    code, out = tool("check_grave045", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
