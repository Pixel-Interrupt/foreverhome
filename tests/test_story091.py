"""0.91 stories, teaching and piles: kills named and summed; the player's story crosses lands (and an
old land's digest gains it once); Teach rows say what is taught; a gated skill is taught to the end,
then its spells; a pile a plan took the last of is gone (game/tools/check_story091.gd)."""
from conftest import tool


def test_story091():
    code, out = tool("check_story091", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
