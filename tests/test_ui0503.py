"""0.50.3 playtest notes on the real screen (game/tools/ui_notes0503_check.gd): an animal's
step drawn between tiles; a fight's end turns Wait off; floating words unshaded; a toast
over an open sheet at any height (0.94: left in its place, not lifted); other places' rot, fires and keeps not toasted; a need
on its own line beside the work's status and bar."""
from conftest import godot


def test_ui0503(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_notes0503_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
