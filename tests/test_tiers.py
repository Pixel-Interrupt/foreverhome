"""Simulation tiers (M5): the bubble and the settlement tier, moving between them, the
item ledger and invariants, the passer-by (game/tools/check_tiers.gd), and a soak:
15 game days of journeys with every invariant checked every game hour."""
import pytest

from conftest import ROOT, tool


def test_tiers():
    code, out = tool("check_tiers", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow  # minutes of simulated years: run with `run_tests.py --all` (CI does)
def test_soak(tmp_path):
    code, out = tool("soak", "--days", "15", "--seed", "4", "--out", str(tmp_path), timeout=900)
    assert code == 0 and "SOAK OK" in out, out
