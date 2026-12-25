"""0.92: the exploring band (a ruin searched in sight and by the numbers, a land beyond a gate
scouted, villages sending their own), the kit a band draws from home by its kind, and the potion
belt (a draught from it costs no round, a vial on it coats the blade, villagers take one up)
(game/tools/check_explore092.gd). The designer's world (`FH_PLAYTEST_WORLD092`, else the
pull-1 world above the checkout) loads and has places to explore."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD092")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:4]]:
        p = Path(base) / "build" / "logs" / "phone" / "pull-1" / "world.json"
        if p.exists():
            return str(p)
    return ""


def test_explore092():
    w = _world()
    code, out = tool("check_explore092", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
