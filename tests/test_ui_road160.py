"""1.6 (game/tools/ui_road160_check.gd): the road's cards, drawn at phone size: guards to hire on a trading band's sheet,
a load to guard for pay, and robbers on the road; each opened as the first sheet of a session, its words whole."""
import pytest
from conftest import tool


@pytest.mark.parametrize("what,maker", [("hire", "check_escort160"), ("guard", "check_escort160"), ("waylay", "check_waylay160")])
def test_ui_road160(tmp_path, what, maker):
    code, out = tool(maker, "--save", str(tmp_path / "world.json"), "--what", what, timeout=600)
    assert "SCRIPT ERROR" not in out and (tmp_path / "world.json").exists(), out
    code, out = tool("ui_road160_check", "--world-dir", str(tmp_path), "--no-new-world", "--no-title", "--what", what, timeout=600)
    assert code == 0 and "SCRIPT ERROR" not in out and "ALL PASS" in out, out
