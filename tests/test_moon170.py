"""1.7 (moon_scene_hang): the moon over the night's sleep goes on moving until its picture has gone, for a
sleep until rested and one until morning (game/tools/ui_moon170_check.gd, on the real screen's own
night). Headless will do: what the picture draws is recorded, not photographed."""
from conftest import godot


def test_moon170(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_moon170_check.gd", "--", "--world-dir", str(tmp_path),
                      "--no-title", "--no-new-world", "--world-seed", "7", timeout=1200)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
