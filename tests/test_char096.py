"""0.96, the sim's side (game/tools/check_char096.gd): the one told to leave is never told by the
player unasked; a village the player heads asks them by a card (Tell them to leave, or Let it go,
which starts the count again), for a covenant broken or a cast seen, held while another petition
waits; a head tells one of their village to leave (their days, then gone; the regard of them and
those close to them); a god chosen at creation, or none; leaving a god stings its followers who know
you; the gods' pros and cons and the Almanac's treatments read from the data; a reload goes on the
same; the designer's world (`FH_PLAYTEST_WORLD`, else the newest pull) loads and Isolation's head is
asked, not spoken for."""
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


def test_char096():
    w = _world()
    code, out = tool("check_char096", *(["--playtest", w] if w else []), timeout=1800)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 14, out


def test_the_toast_reads_who_was_told():
    main = (ROOT / "game" / "view" / "main.gd").read_text()
    assert "int(ev.who[1]) == pc.id" in main
    assert '"You told %s to leave %s: %s"' in main
