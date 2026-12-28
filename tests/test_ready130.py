"""1.3 (villages_ready): a new land lived by the day step meets a new character with its villages'
fields dug, not still to dig (game/tools/check_ready130.gd)."""
from conftest import godot


def test_ready130(tmp_path):
    code, out = godot("--script", "res://tools/check_ready130.gd", "--", "--out", str(tmp_path), timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
