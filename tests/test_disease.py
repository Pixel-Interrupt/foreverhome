"""Sickness (Slice 5): catching by cold, hunger and contact; the course; treatment in time;
death; immunity; the day step; old worlds load well (game/tools/check_disease.gd)."""
from conftest import ROOT, tool


def test_disease():
    code, out = tool("check_disease", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
