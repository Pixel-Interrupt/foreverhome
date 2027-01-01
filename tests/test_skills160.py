"""1.6 gathering apart from making (game/tools/check_skills160.gd): each job from the land in the skill it
belongs to, the four gathering skills everyone's and nobody's to teach, older worlds given them once, and
a builder's aim no longer served by firewood."""
from conftest import ROOT, tool


def test_skills160():
    code, out = tool("check_skills160", "--fixtures", str(ROOT / "fixtures" / "saves" / "releases"), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
