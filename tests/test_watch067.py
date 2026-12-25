"""0.67: raid timing and the watch, and flags on the map (game/tools/check_watch067.gd,
sim/systems/strike.gd, sim/systems/flags.gd). A refused band strikes by its leader's nature: a bold
one by day within a few hours, a cautious one at night, anyone else by day after longer, always in
the day's light; the warning is "The village will post a watch"; villagers keep near home, armed,
guards by the stores by day too, and go back to work once it's over; a band beaten before it strikes
doesn't come; a band off the player's eyes is a clash by day or night by the same rule; a skip
settles it at once; a band refused before the rule comes at night; saves go on exactly. Flags are
placed, refused, kept with the world and taken away; an older world has none. Again on the player's
world (`FH_PLAYTEST_WORLD15`, else build/logs/phone/world15.json above the checkout) when it is here."""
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


def test_watch067():
    w = _world15()
    code, out = tool("check_watch067", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 14, out
