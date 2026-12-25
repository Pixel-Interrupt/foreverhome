"""1.1 (import_paths): an imported world file can't write outside the world's folder: its maps'
names must be real keys its world map lists, each map a world, and at start-up only the game's own
trial journal is obeyed (game/tools/check_import110.gd)."""
from conftest import tool


def test_import110():
    code, out = tool("check_import110", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
