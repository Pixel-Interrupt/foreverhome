"""0.96: villagers smelt ore into iron (game/sim/systems/home_crafts.gd: smelt_iron kept up to two
bars a head, make_charcoal fed to it; game/tools/check_smelt096.gd): a village with a forge, a
smith, ore, and charcoal (or firewood to burn it from) smelts in the bubble, the hourly tier, and
the day step; no forge or no ore, none; never the player's household; a reload mid-smelt goes on
the same; the iron is forged from and priced as it stands; and the designer's newest world
(`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above the checkout) loads and runs."""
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


def test_smelt096():
    w = _world()
    code, out = tool("check_smelt096", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out
