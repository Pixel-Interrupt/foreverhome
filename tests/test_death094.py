"""0.94, the death flow and starting again, the sim's side (game/tools/check_death094.gd): a newcomer
named by the player in a village here, names cleaned; the lands a new character may begin on; a new
character on a new land after a death (the land made, a home in the village picked on its own picker, the land left
frozen with the dead resting there, the lineage, their own explored corner, the event); a reload
identical; back across, the newcomer is the player there; a living character lives on in the land
left; the designer's newest world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone
above the checkout) loads as it was and begins again on a new land; a failed experiment's attribute
point comes back after the season (an older world's only where the log tells of it)."""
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


def test_death094():
    w = _world()
    code, out = tool("check_death094", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out
