"""0.46 speed in the live game: the night runs a slice a frame under a tent under the stars
(the same world however it is sliced, and the same as stepping every tick), and the caches
behind the speed give the answers the old scans gave (game/tools/check_live046.gd)."""
from conftest import godot, tool


def test_live046():
    code, out = tool("check_live046", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out


def test_live046_screen(tmp_path):
    """A practice round's half hour runs a slice a frame through the real screen."""
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_live046_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
