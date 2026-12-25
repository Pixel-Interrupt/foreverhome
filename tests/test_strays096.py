"""0.96: a fed stray stays about where it was fed, raids a store for meat when hungry, and is seen off
by anyone near (game/sim/systems/strays.gd; game/tools/check_strays096.gd)."""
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


def test_strays096():
    w = _world()
    env = dict(os.environ)
    if w:
        os.environ["FH_PLAYTEST_WORLD"] = w
    try:
        code, out = tool("check_strays096", timeout=1200)
    finally:
        os.environ.clear()
        os.environ.update(env)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 4, out
