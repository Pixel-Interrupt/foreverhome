"""0.93, the designer's notes of 2026-12-17, the sim's side (game/tools/check_ui093.gd): reeds are a
drinking spot for everyone; a path's tile part done keeps its work (a one-off and a tile laid as you
walk carry on); planning a path as you walk, the household laying the plans, plans saved; the
headship card (Take it, Let someone else, a lapse, an NPC successor, held behind another petition);
the empty villages' brown ground grassed once; the designer's newest world (`FH_PLAYTEST_WORLD`,
else the newest pull under build/logs/phone above the checkout) and its maps."""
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


def test_ui093():
    w = _world()
    code, out = tool("check_ui093", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert "SCRIPT ERROR" not in out, out
    assert out.count("PASS ") >= 13, out
