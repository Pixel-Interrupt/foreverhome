"""0.43 screens (game/tools/check_ui043.gd): a tap on a pack row opens the thing's card; a
talk ends the Wait toggle; a ruin's find isn't hidden by "picked over"; the warmth sheet
lists a hearthglow; a field ripening mid-tend offers Harvest (and a harvest the pack can't
take is on Now as a row to make room); Do rows are titles with pictures, can't-do last."""
from conftest import godot


def test_ui043(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/check_ui043.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
