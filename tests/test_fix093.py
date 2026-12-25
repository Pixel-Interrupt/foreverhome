"""0.93, the designer's playtest notes of 2026-12-18: pens outlined on the land map; a saved input
grows unlikely round after round; bands sent somewhere flag where they're headed; mastering a craft
is never fighting; a new character sees their own explored map (and the designer's world, when it
is above the checkout or in FH_PLAYTEST_PULL093, is put right once); a stone axe is a weapon; salting
takes any number (game/tools/check_fix093.gd)."""
import os
from pathlib import Path

from conftest import tool

ROOT = Path(__file__).resolve().parent.parent


def _pull():
    env = os.environ.get("FH_PLAYTEST_PULL093")
    if env and Path(env, "world.json").exists():
        return env
    for p in sorted(ROOT.parent.glob("pull-1")):
        if (p / "world.json").exists():
            return str(p)
    return ""


def test_fix093():
    args = []
    pull = _pull()
    if pull:
        args = ["--pull", pull]
    code, out = tool("check_fix093", *args, timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
