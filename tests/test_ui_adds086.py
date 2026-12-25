"""0.86 playtest notes on the screen (game/tools/ui_adds086_check.gd): a stone path laid as you walk
with a part-loaded handcart, the thumb lifted while a tile is being laid, finishes that tile alone
with no "time stops with the tile half laid", slow frames or not."""
from conftest import godot


def test_ui_adds086(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_adds086_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
