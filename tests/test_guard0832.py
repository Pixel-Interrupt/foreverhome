"""0.83.2 playtest fix: a guard pledge kept by where the deed was done (game/tools/check_guard0832.gd).

A hunter's guard for a village is kept by killing or subduing one hostile, or one of a band, near
it, read by where the deed was done (the dead have no position): a band's last people killed at
their camp keeps it, a raider killed near the place keeps it, a killing far off (or of a villager)
doesn't; a band with nobody living left ends at once, live and on load, not at midnight. The
designer's pull (build/logs/phone/pull-1 above the checkout, or `FH_PLAYTEST_PULLS`, a
folder holding it) is skipped cleanly when absent."""
import os

from conftest import tool


def test_guard0832():
    pulls = os.environ.get("FH_PLAYTEST_PULLS", "")
    code, out = tool("check_guard0832", *(["--pulls", pulls] if pulls else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 5, out
