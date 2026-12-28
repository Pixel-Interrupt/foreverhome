"""1.3.2 (ask `tall_icons`): a tall building's picture doesn't make its button taller (game/tools/check_icons132.gd)."""
from conftest import tool


def test_icons132():
    code, out = tool("check_icons132", timeout=120)
    assert code == 0 and "ALL PASS" in out, out[-3000:]
