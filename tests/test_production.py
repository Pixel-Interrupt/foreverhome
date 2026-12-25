"""Production (M3): gathering, cooking, fires, spoilage, storage, carrying, building,
skills (game/tools/check_production.gd)."""
from conftest import ROOT, tool


def test_production():
    code, out = tool("check_production", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=400)
    assert code == 0 and "ALL PASS" in out, out
