"""Needs (M2): the design's deprivation timelines, warmth from clothes, walls and fire,
eating and drinking, sleep until rested, health and death (game/tools/check_needs.gd)."""
from conftest import ROOT, tool


def test_needs():
    code, out = tool("check_needs", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 18, out
