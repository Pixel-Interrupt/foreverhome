"""0.88: the hollow art turns every god from whoever learns it (game/tools/check_hollow088.gd)."""
from conftest import tool


def test_hollow088():
    code, out = tool("check_hollow088", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
