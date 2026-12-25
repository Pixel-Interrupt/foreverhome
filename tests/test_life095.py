"""0.95 (the designer's notes of 2026-12-19), the sim's side (game/tools/check_life095.gd): walls
block everyone's walking and gates let friends through but not hostiles; gates only on a wall or in
its line; older worlds gated once on load where walls cross roads and paths and in their gaps, every
dwelling and store still reachable; a chore taken on by the player (theirs, flagged, done, stale,
given up, saved); Bury says where the burial ground is; traders never loaded past their limit; the
designer's newest world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the
checkout) loads, gated and reachable, traders within their limit."""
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


def test_life095():
    w = _world()
    code, out = tool("check_life095", *(["--playtest", w] if w else []), timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out
