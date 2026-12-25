"""0.94, the designer's notes and answers of 2026-12-18, the sim's side (game/tools/check_ui094.gd):
map flags are the character's who placed them (a new character sees none of the last one's; old
flags claimed by their placer; saved and loaded); saplings and berry cuttings only in spring, villagers
too; a shrine raised to a temple centred on its spot, else the nearest fit; a well is a well; no food
is none; a fire fed from a store of home beside you; and of 2026-12-19: 3x3 temples (old 2x2 ones grown
in place), a new character's own book of villages and rumoured sites (the old kept aside), planting
in spring only, a real rabbit or deer browsing a young planting near the player (chased off by walking
near), at dawn or at dusk (by a hash, awake for it); a temple half again as costly (a raising under way
keeps what was delivered); the designer's newest world (`FH_PLAYTEST_WORLD`,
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


def test_ui094():
    w = _world()
    code, out = tool("check_ui094", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert "SCRIPT ERROR" not in out, out
    assert out.count("PASS ") >= 24, out
