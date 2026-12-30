"""1.5: the oxcart, a cart a cow pulls and a person drives over land (game/tools/check_oxcart150.gd)."""
from conftest import godot, tool


def test_the_oxcart():
    code, out = tool("check_oxcart150", timeout=300)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out


def test_the_oxcart_on_the_screen(tmp_path):
    """Hitched, driven, and left, in Do and on the map; its hold on the trade sheet; how long the
    way is on News, Prices (game/tools/ui_oxcart150_check.gd)."""
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_oxcart150_check.gd", "--",
                      "--world-dir", str(tmp_path), "--no-new-world", timeout=600)
    assert code == 0 and "ALL PASS" in out, out
