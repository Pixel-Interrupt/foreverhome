"""Skipping ahead (Slice 2): the day step, ageing, offspring, migrants, and
the stranger after (game/tools/check_skip.gd). The two forty-year runs are tests of their own, so
lanes can run them beside each other."""
import re

import pytest

from conftest import GAME, tool

LONG = ["the_old_die", "children_come_home_grown"]
SHORT = ["a_year_in_the_day_step", "winter_in_the_day_step", "the_skip_ends_with_a_stranger", "the_skip_is_the_same_after_a_reload"]


def _run(names, timeout):
    code, out = tool("check_skip", *names, timeout=timeout)
    assert code == 0 and "ALL PASS" in out, out
    for n in names:
        assert f"PASS {n}" in out, out


def test_every_scenario_is_run():
    text = (GAME / "tools" / "check_skip.gd").read_text()
    names = re.search(r"for name in \[(.+?)\]:", text, re.S).group(1)
    assert sorted(re.findall(r'"(\w+)"', names)) == sorted(LONG + SHORT)


@pytest.mark.slow  # minutes of simulated years: run with `run_tests.py --all` (CI does)
def test_skip():
    _run(SHORT, 3600)


@pytest.mark.slow
@pytest.mark.parametrize("name", LONG)
def test_forty_years(name):
    _run([name], 10800)
