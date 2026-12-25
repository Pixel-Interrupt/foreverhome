"""0.63: the simulation's findings from the overnight phone playtest of 0.61 (game/tools/check_sim063.gd):
a band at a poor camp seeks game only where the trees stand, cooks its meat away from the player,
moves on when lean for days with land left, puts up a second lean-to for the bedless, and sends its
hungriest to villages that can take them in; a promised hand is kept only by the player's own work
(finished by others first, it lapses); the household tends its young plantings before they count
neglect; water drawn goes to the hut short of it, and the thirst hint says where home keeps water;
Eat says when each piece is only a mouthful. On the player's world (world14, day 204) the Blackmere
band no longer wastes away at its lean-to, and the lessons turned down day after day stay at rest
(`FH_PLAYTEST_WORLD14`, else build/logs/phone/world14.json above the checkout)."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world14():
    env = os.environ.get("FH_PLAYTEST_WORLD14")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world14.json"
        if p.exists():
            return str(p)
    return ""


def test_sim063():
    w = _world14()
    code, out = tool("check_sim063", *(["--playtest", w] if w else []), timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 13, out
