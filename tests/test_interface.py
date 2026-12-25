"""0.40 piece U, the interface (game/tools/check_interface.gd): the start-up shows the hearth
from the boot splash to the title and keeps it moving, Do opens on Now (only what can be done),
and the floating words cover every AI goal without crowding."""
from conftest import godot


def test_interface(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/check_interface.gd", "--",
                      "--world-dir", str(tmp_path), timeout=420)
    assert code == 0 and "ALL PASS" in out, out
