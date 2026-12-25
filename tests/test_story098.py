"""0.98 (legacy_story): a life's mark (game/tools/check_story098.gd). Every person's lifetime record
(`ai.legacy`, sim/systems/legacy.gd) is written as the deeds are written, the same for the player and
anyone, and the life story opens with "Their mark" (view/legacy_text.gd): impact, not lists, at most
four lines, biggest first. The healed and the children they went on to have (a dead healer's story
keeps unfolding), the killed and what they had done, the food brought in against what the village
eats, places come to and founded, capped lists, a reload, an older world read from its log once, the
tally's cost, and the designer's world (`FH_PLAYTEST_WORLD`, else the newest pull under
build/logs/phone above the checkout; read only)."""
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


def test_story098():
    w = _world()
    code, out = tool("check_story098", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 15, out


def test_the_tally_rides_world_record():
    world = (ROOT / "game/sim/state/world.gd").read_text()
    assert "Legacy.KINDS.has(kind)" in world
    legacy = (ROOT / "game/sim/systems/legacy.gd").read_text()
    assert "Ties and cost:" in legacy
    assert "Ties and cost:" in (ROOT / "game/view/legacy_text.gd").read_text()
