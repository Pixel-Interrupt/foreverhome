"""0.55 (E): the terrain painted in chunks near the view and the structures' sprites only near
it: walking and carried across chunk edges, summer and winter, near and far, every tile on screen
has the plan's tile and nothing is painted far off; drawn lights dim as over every fire on the
map; a changed tile is repainted where painted and later where not
(game/tools/ui_view055_check.gd). The pixels against the whole map's layer: tools/shots055.gd
and tools/compare_shots055.gd, by hand (two builds)."""
from conftest import godot


def test_view055(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_view055_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
