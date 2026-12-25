"""0.92 on the real screen (game/tools/ui_explore092_check.gd): Talk → Band has Explore with how
many places; Band status shows what each drew for the trip; the Pack shows the potion belt worn and
the draught on it; Help has the exploring band, the kit and the belt."""
from conftest import godot


def test_ui_explore092(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_explore092_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
