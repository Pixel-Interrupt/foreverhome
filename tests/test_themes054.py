"""0.54: themed villages (game/tools/check_themes054.gd): a village's bent is 40% its head and 60%
its people, drifting over a season; it shifts the household's wants, sets opposed villages apart,
drives a caster out of a village against magic, never raises what is against its ways and raises
what fits; new aims are drawn by traits; belonging follows a shared view; misfits leave for
like-minded villages; trade follows the bent; it saves, and old worlds load. And on the real
screen (game/tools/ui_themes054_check.gd): the village's ways on its chore board and the Talk
sheet, and its head may say what it is about."""
from conftest import ROOT, godot, tool


def test_themes054():
    code, out = tool("check_themes054", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out


def test_themes054_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_themes054_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
