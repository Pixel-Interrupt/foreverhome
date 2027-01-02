"""1.7 (game/tools/ui_bands170_check.gd): the screens of the road's asks at phone size, each in a world its own check
makes: nobody for hire and why, the household's word for the days on the road, and the cow robbers ask for."""
from conftest import tool


def test_ui_bands170(tmp_path):
    code, out = tool("ui_bands170_check", "--world-dir", str(tmp_path), "--no-new-world", "--world-seed", "7", "--no-title", timeout=1200)
    assert code == 0 and "SCRIPT ERROR" not in out and "ALL PASS" in out, out
