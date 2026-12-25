"""Hardening (Slice 6): a body gets used to what it lives with (game/tools/check_hardening.gd)."""
from conftest import tool


def test_hardening():
    code, out = tool("check_hardening", timeout=400)
    assert code == 0 and "ALL PASS" in out, out
