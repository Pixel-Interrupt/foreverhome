"""0.82 Magic Expansion (game/tools/check_magic082.gd; sim/systems/magic.gd, sim/systems/tutor.gd).

Per-spell hidden XP; modifiers grown on an exponential curve from each spell's own list, each one
doing what it says (Firebolt's burn, free next and quick feet; Unweave's block, stun and reach) and
raising the price; each spell's cooldown in a fight blocking a recast, with the fallback to the next
bolt, the method's own and a stance card's slot; villagers the same; offering to teach only what
they lack, taken or refused by regard and honour, a lesson with the player as teacher; a refused
offer of dark magic costs regard and is remembered; saves and loads; an older world's casters start
with XP from their magic, once. The designer's world (`FH_PLAYTEST_WORLD_MAGIC082`, else the
phone pull (build/logs/phone/pull-1*/world.json) above the
checkout) loads with its casters seeded."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_MAGIC082")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        for p in sorted((Path(base) / "build" / "logs" / "phone").glob("pull-1*/world.json")):
            return str(p)
    return ""


def test_magic082():
    w = _world()
    code, out = tool("check_magic082", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 23, out
