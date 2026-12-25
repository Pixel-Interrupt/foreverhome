"""0.96: someone moving to a village asks its head first (game/sim/systems/welcome.gd;
game/tools/check_welcome096.gd): the player as head gets a card (take them in, or turn them away,
remembered for a month); a villager head decides by regard; a village nobody heads takes anyone;
the designer's newest world (`FH_PLAYTEST_WORLD`, else the newest pull) asks too."""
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


def test_welcome096():
    w = _world()
    env = dict(os.environ)
    if w:
        os.environ["FH_PLAYTEST_WORLD"] = w
    try:
        code, out = tool("check_welcome096", timeout=1200)
    finally:
        os.environ.clear()
        os.environ.update(env)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 5, out
