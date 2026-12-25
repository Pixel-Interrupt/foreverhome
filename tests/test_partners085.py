"""0.85: more than one partner: an open heart (curious and caring) may take a second, one such
household a village; the player is free; no jealousy; children, the household, deaths, the
family sheet and saves take more than one; rare in new worlds; the Character sheet lists every
partner (game/tools/check_partners085.gd, game/tools/ui_partners085_check.gd)."""
from conftest import godot, tool


def test_partners085():
    code, out = tool("check_partners085", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_partners085_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_partners085_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
