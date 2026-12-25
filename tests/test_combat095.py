"""0.95 (the designer's decisions of 2026-12-19): parry and riposte, a shield blocking shots (one
rule with the old tower-shield cover), sickness nursed by the hours actually spent abed, the Sower's
store threshold, the Green's bare-ground warning and stop (villagers look past such ground), and
the Anvil's warning before a word lapses (game/tools/check_combat095.gd). The designer's newest
world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the checkout) loads,
runs six hours, and round-trips."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_combat095():
    w = _world()
    code, out = tool("check_combat095", *(["--playtest", w] if w else []), timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 17, out
