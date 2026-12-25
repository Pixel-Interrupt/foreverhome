"""0.97: minting (game/sim/systems/mint.gd, game/sim/systems/silver.gd; game/tools/check_mint097.gd):
silver veins by the rule on made maps (one or two, none on some), on maps made now and, once, on
older made maps loaded; only a village's head strikes, at its own mint, with a die; an ingot is
exactly ten coin; coin's worth falls with what is struck, so prices rise; neighbours with no pact
take it ill; an NPC head mints too, rarely; the die cracks now and then; the plan is found, bought,
and wanted; a reload mid-way goes on the same; and the designer's newest world (`FH_PLAYTEST_WORLD`,
else the newest pull under build/logs/phone above the checkout) gets its veins once and runs."""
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


def test_mint097():
    w = _world()
    code, out = tool("check_mint097", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out
