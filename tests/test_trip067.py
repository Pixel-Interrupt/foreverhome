"""0.67: bands for your own endeavours (game/tools/check_trip067.gd, sim/systems/trip.gd). A trip is
set (raid, caravan, hunt, patrol) and a band gathered for it: a timid villager won't raid and says
so, a bold one joins, a hunter comes to a hunt, anyone of any village may be asked, a volunteer comes
and offers, members gather to the leader; a head setting out with a band leaves a stand-in who
decides by their own nature and the head hears of it as news when they meet; alone, the petition
reaches the head. A raid, a caravan (to a village and beyond a gate), a hunt and a patrol each come
to an end with their real effects; away from the player and in a skip by the numbers; a save
mid-trip goes on exactly; the player's newest world (world15, `FH_PLAYTEST_WORLD15`, else
build/logs/phone/world15.json above the checkout) loads and goes on."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world15():
    env = os.environ.get("FH_PLAYTEST_WORLD15")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world15.json"
        if p.exists():
            return str(p)
    return ""


def test_trip067():
    w = _world15()
    code, out = tool("check_trip067", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 19, out
