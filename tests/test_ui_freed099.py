"""0.99 on the screen (game/tools/ui_freed099_check.gd): a sheet redrawn over and over, its rows freed
while still being laid out, logs no "Lambda capture ... was freed" error (the phone's logs after 0.97
had 860 of them in a day's play, from `Sheet.inside`'s rows)."""
from conftest import godot


def test_ui_freed099(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_freed099_check.gd", "--",
                      "--world-dir", str(tmp_path), "--no-new-world", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert "Lambda capture" not in out, out
    assert code == 0 and "ALL PASS" in out, out
