"""1.6 (game/tools/ui_told160_check.gd): what one person tells the player in a breath is one notification, a rumour that
doesn't ring true in with the rest."""
from conftest import tool


def test_told160(tmp_path):
    code, out = tool("ui_told160_check", "--world-dir", str(tmp_path / "w"), "--new-world", "--no-title", timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
