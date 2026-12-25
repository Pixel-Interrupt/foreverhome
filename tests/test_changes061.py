"""0.61 (playtest: "main menu - let's add a changelog. a few bullets for each release, and give
each release a snappy name"): Menu → Changes, from game/view/changelog.gd; the newest entry is no
older than export_presets.cfg's version and that version has one; the menu still fits a phone
(game/tools/ui_changes061_check.gd)."""
from conftest import godot


def test_changes061_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_changes061_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
