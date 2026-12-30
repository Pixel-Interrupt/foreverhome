"""1.5: the filter over Do's tabs, Craft's "Can't do here", and what a need settles towards a line a
value (game/tools/ui_filter150_check.gd)."""
from conftest import godot


def test_the_filter_and_the_need_cards(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_filter150_check.gd", "--",
                      "--world-dir", str(tmp_path), "--no-new-world", timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
