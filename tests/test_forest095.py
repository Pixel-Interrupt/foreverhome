"""0.95, the forest release (game/tools/check_forest095.gd): the woods creep over a skipped decade
without swamping a living village; an abandoned field and a deserted village's earth go back; forest
floor comes up between trees and walks as grass; the forest path laid by the player and by a hunters'
village (at the map's making and as their chore), as quick as an earth path; a cairn opened only by
walking up and opening it (a villager the same way); a save and reload going on identically; an
older world's caches raised as cairns once; the designer's newest world loads and a skipped year
runs (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the checkout)."""
from conftest import tool
from test_death094 import _world


def test_forest095():
    w = _world()
    code, out = tool("check_forest095", *(["--playtest", w] if w else []), timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 10, out
