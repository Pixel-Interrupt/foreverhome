"""The Lead sheet (Slice 6) on the real game screen, driven headless (0.79: companies are
gone): nothing offers to found or join one; a group's members with their loyalty and no
orders; the sheet when someone else leads, and Leave (game/tools/ui_groups_check.gd)."""
from conftest import godot


def test_lead_sheet(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_groups_check.gd", "--", "--world-dir", str(tmp_path), timeout=300)
    assert code == 0 and "ALL PASS" in out, out
