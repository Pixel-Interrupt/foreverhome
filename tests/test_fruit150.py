"""1.5: fruit trees: wild grafts, grafts of one's own, a tree that bears once a year, late frost on the
blossom, orchards in rows, wild trees that bear too (1.6), and an orchard at a new world's farming villages (game/tools/check_fruit150.gd)."""
from conftest import godot, tool


def test_fruit_trees():
    code, out = tool("check_fruit150", timeout=900)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out


def test_fruit_trees_on_the_screen(tmp_path):
    """An orchard through the year, what Do offers beside it, what a tapped tree says, and a wild tree in
    blossom among the woods (game/tools/ui_fruit150_check.gd)."""
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fruit150_check.gd", "--",
                      "--world-dir", str(tmp_path), "--no-new-world", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
