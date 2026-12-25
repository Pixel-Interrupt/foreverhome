"""0.62: two ways to travel. A tent, made, carried, pitched, slept in and struck; a raft, built by the
water, taken across a river and up a bank, saved mid-river, taken by someone else
(game/tools/check_travel062.gd)."""
from conftest import godot, tool


def test_travel062():
    code, out = tool("check_travel062", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_travel062_screen(tmp_path):
    """Do → Pitch the tent, Strike the tent, Board the raft, Step off the raft; the d-pad poles
    the raft out and the map draws it under the player (game/tools/ui_travel062_check.gd)."""
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_travel062_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
