"""Farming (Slice 4): fields, sowing, growth, tending, harvest, frost and rot, the AI in
both tiers, the day step, saves (game/tools/check_farming.gd)."""
from conftest import ROOT, tool


def test_farming():
    code, out = tool("check_farming", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
