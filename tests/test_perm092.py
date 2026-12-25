"""0.92: the permanent band (game/tools/check_perm092.gd, sim/systems/camp_band.gd) and Tend, a
healer's trip (sim/systems/tend.gd). Making a trip band permanent leaves home (the player too; a
partner follows only on a yes) for a camp; it saves and loads; trips from camp keep the band; Tend
treats a village's sick and is paid, and an NPC healer goes where nobody sees to them; moving camp,
founding a village at the camp, joining a village and asking tribute; the lead is taken only by a
challenge; the player's death leaves the band to a new leader who is the first heir; a raided village
sends a patrol at the camp; the designer's newest world (`FH_PLAYTEST_WORLD`, else the newest pull
under build/logs/phone above the checkout) loads, makes a band permanent and goes on."""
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


def test_perm092():
    w = _world()
    code, out = tool("check_perm092", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert "SCRIPT ERROR" not in out, out
    assert out.count("PASS ") >= 14, out
