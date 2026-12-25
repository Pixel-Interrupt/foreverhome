"""The wider world (Slice 7): far settlements founded once per world, their hard seasons,
migrants and rumour, traders in by the gate and out again with the ledger exact, the day
step's visits, and a save that continues identically (game/tools/check_far.gd)."""
from conftest import ROOT, tool


def test_far():
    code, out = tool("check_far", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 11, out
