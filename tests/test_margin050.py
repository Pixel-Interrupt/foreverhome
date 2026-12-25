"""0.50 the margin: the land feels its numbers (wild yields fall with harvesting pressure per
area, in every tier), lean and good years run together across the region, and a household
notices who pulls their weight (game/tools/check_margin050.gd)."""
import pytest

from conftest import tool


def test_margin050():
    code, out = tool("check_margin050", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow  # a century skipped: run with `run_tests.py --all` (CI does)
def test_margin050_century():
    # 0.85: a century skipped takes 3-4.5 h on the dev PC (load 2-3): the margin century ran out of its
    # 4 h at load 2.2-2.9 on int085. Not a regression (0.84.0 and 0.85 take the same over seed 11's
    # first 20 years, 616 s against 597 s): seed 11's villages grow from 8 to 40-70 people, ~2 s a
    # person-year in the day step. check_skip guards the rate a person-day instead of the total.
    code, out = tool("check_margin050", "--only", "a_century_skip_ends_with_living_villages", timeout=25200)
    assert code == 0 and "ALL PASS" in out, out
