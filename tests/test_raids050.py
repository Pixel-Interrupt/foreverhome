"""Trouble that keeps pace, and grudges (0.50) (game/tools/check_raids050.gd)."""
import pytest

from conftest import tool


def test_raids050():
    code, out = tool("check_raids050", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out


@pytest.mark.slow  # ten years skipped on a fresh world: run with `run_tests.py --all` (CI does)
def test_raids050_ten_years():
    code, out = tool("check_raids050", "--slow", timeout=3600)
    assert code == 0 and "ALL PASS" in out, out
