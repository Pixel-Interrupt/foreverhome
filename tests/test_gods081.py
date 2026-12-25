"""0.81 Gods & religion (game/tools/check_gods081.gd; sim/systems/gods.gd).

Six gods; each person follows one or none, pulled by their traits, their life aim and the people at
home they think well of; the godless; villagers offer from the household's stores with no walk;
favour by the shrine's level; shrines laid and raised by followers only; answered prayers real but
rare, and what each does; every taboo's cost; belonging by fellow worshippers; moving for faith;
pacts and levies readier between heads of one god; the player chooses and changes (favour resets)
and offers by hand; no world.rng draws; saves and loads. The designer's world
(`FH_PLAYTEST_WORLD_GODS081`, else the phone pull (build/logs/phone/pull-1*/world.json) above
the checkout) loads with everyone's faith taken up, once."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD_GODS081")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        for p in sorted((Path(base) / "build" / "logs" / "phone").glob("pull-1*/world.json")):
            return str(p)
    return ""


def test_gods081():
    w = _world()
    code, out = tool("check_gods081", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 21, out
