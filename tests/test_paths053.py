"""0.53: paths, their own layer under the buildings: earth and stone laid a tile at a time or as
you walk, quicker underfoot (the route grid patched in place); a building stands on a path and a
path runs under one, and taking either down leaves the other; desire lines worn by feet and
grown over when left; villagers lay paths between the buildings of home as a low chore; saved,
reloaded, and old worlds load with none (game/tools/check_paths053.gd, ui_paths053_check.gd)."""
from conftest import ROOT, godot, tool


def test_paths053():
    code, out = tool("check_paths053", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_paths053_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_paths053_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
