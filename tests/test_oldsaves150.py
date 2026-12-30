"""1.5 (old_save_checks): worlds saved by 1.2.2 and 1.3.2 open in this build, are lived in, and are written and
read again with nothing lost (game/tools/check_oldsaves150.gd). Each public release gets a save of its own here:
fixtures/saves/releases/v<format>_release_<version>.json, a made world of that build a few days old."""
from conftest import ROOT, tool


def test_saves_of_older_releases():
    code, out = tool("check_oldsaves150", "--fixtures", str(ROOT / "fixtures" / "saves" / "releases"), timeout=600)
    assert code == 0 and "ALL PASS" in out and "SCRIPT ERROR" not in out, out
    assert out.count("PASS v17_release_") >= 2, out
