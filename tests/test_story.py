"""The storyteller and petitions (0.39) (game/tools/check_story.gd)."""
from conftest import tool


def test_story():
    code, out = tool("check_story", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
