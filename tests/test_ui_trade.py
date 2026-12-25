"""The Trade sheet (Slice 5) on the real game screen, driven headless: Trade from the talk
sheet, the two lists with their valuations, the verdict moving with the table, an accepted
offer moving the goods, a refusal in words (game/tools/ui_trade_check.gd)."""
from conftest import godot


def test_trade_sheet(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_trade_check.gd", "--", "--world-dir", str(tmp_path))
    assert code == 0 and "ALL PASS" in out, out
