"""The Vertical Slice 1 success criteria that can be checked headless
(game/tools/check_slice.gd): a day's work in the village with the homestead consistent
on return; winter kills the unprepared and spares the prepared; trouble happens on its
own within three weeks, without anyone dying in an ordinary spring."""
import pytest

from conftest import tool


@pytest.mark.slow  # minutes of simulated years: run with `run_tests.py --all` (CI does)
def test_slice_criteria():
    code, out = tool("check_slice", timeout=1200)   # 0.81: criterion 3 lives longer when the household survives (godsperf081), not slower per person
    assert code == 0 and "ALL PASS" in out, out
