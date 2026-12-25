"""A starving pet's call on the real screen (0.72, game/tools/ui_pets072_check.gd): beside the
player a starving cat opens a talk sheet ("The cat meows at you, over and over." / "Maybe it's
hungry.") with Feed it and Not now, once; Feed it feeds it from the pack; a dog's sheet has its own
words; a call put by without an answer stays on the status line and isn't opened again; a hungry
pet's own sheet has Feed it; the almanac's cat page says it comes to you when it's hungry."""
from conftest import godot


def test_ui_pets072(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_pets072_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
