"""0.85: raiders pick targets they can win against: the starving still raid, at the place they
can best take food from; a strong band goes for plenty (game/tools/check_raids085.gd)."""
from conftest import tool


def test_raids085():
    code, out = tool("check_raids085", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
