"""1.4: the long run, once (game/tools/check_century140.gd): a world with its land strained far past
full lived on, its villages, its land, and its cost looked at, then saved, loaded, and played on.
Twenty years hold the phone's build; a hundred hold a public release (`run_tests.py --century`)."""
import os

import pytest

from conftest import tool


def _years(n, timeout):
    keep = ["--keep", os.environ["FH_CENTURY_KEEP"]] if "FH_CENTURY_KEEP" in os.environ else []
    code, out = tool("check_century140", "--years", str(n), *keep, timeout=timeout)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow
def test_twenty_years():
    _years(20, 7200)


@pytest.mark.century   # hours: 3 to 6 on the machines it has run on
def test_a_hundred_years():
    _years(100, 36000)
