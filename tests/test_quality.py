"""Item quality and materials saved by skill (0.30, systems/quality.gd): the chances by
skill, plain work in a bad state, what a grade does, grades surviving every move and a
save, the ledger, old fixtures, the day step, determinism (game/tools/check_quality.gd)."""
from conftest import ROOT, tool


def test_quality():
    code, out = tool("check_quality", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
