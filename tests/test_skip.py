"""Skipping ahead (Slice 2): the day step, ageing, offspring, migrants, a century in a
few minutes, the stranger after (game/tools/check_skip.gd)."""
import pytest

from conftest import tool


@pytest.mark.slow  # minutes of simulated years: run with `run_tests.py --all` (CI does)
def test_skip():
    # 0.85: a century skipped takes 3-4.5 h on the dev PC (load 2-3): the margin century ran out of its
    # 4 h at load 2.2-2.9 on int085. Not a regression (0.84.0 and 0.85 take the same over seed 11's
    # first 20 years, 616 s against 597 s): seed 11's villages grow from 8 to 40-70 people, ~2 s a
    # person-year in the day step. check_skip guards the rate a person-day instead of the total.
    code, out = tool("check_skip", timeout=28800)
    assert code == 0 and "ALL PASS" in out, out
