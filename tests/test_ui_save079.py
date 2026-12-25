"""0.79, the save policy (designer, 2026-12-06; game/tools/ui_save079_check.gd): nothing saved while
the pad is held or Wait runs, nor on the pad's lift; Wait going off, a sheet opening and the safety
net (five real minutes, at a still moment) save; a snapshot under way is let go when time starts and
made again at the next stop; a change made while still is on disk by the next pause."""
from conftest import godot


def test_ui_save079(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_save079_check.gd", "--",
                      "--world-dir", str(tmp_path), "--no-new-world", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
