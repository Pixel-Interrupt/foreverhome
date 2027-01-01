"""1.6 (game/tools/check_standby160.gd, systems/stand_by.gd): a band sent to defend a village keeps watch, talks, and lends a hand
while it waits, and fights when the strike comes."""
from conftest import tool


def test_standby160():
    code, out = tool("check_standby160", timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "FAIL" not in out and "PASS" in out, out


def test_ui_standby160(tmp_path):
    (tmp_path / "w").mkdir()
    code, out = tool("check_standby160", "--save", str(tmp_path / "w" / "world.json"), timeout=600)
    assert code == 0 and "SCRIPT ERROR" not in out, out
    code, out = tool("ui_standby160_check", "--world-dir", str(tmp_path / "w"), "--no-new-world", "--no-title", timeout=600)
    assert code == 0 and "SCRIPT ERROR" not in out and "ALL PASS" in out, out
