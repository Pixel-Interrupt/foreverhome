"""0.69 "Fealty": defending pact partners, and levies (game/tools/check_defend069.gd,
sim/systems/defend.gd, sim/systems/pact_link.gd). A village under a pact refuses a band, and each
village bound to it is called on: its protector, its allies, and the villages it protects (a levy).
An NPC head answers by nature, regard, duty, the odds and the walk, and really sends people, who walk
there and count in the clash off the player's eyes and fight live in the bubble. The player heading
a village called on gets a card: "I'll come" there in time is a live fight, late is a broken word; a
levy refused is a broken word at once, and twice ends the pact; a band gone first breaks nobody's
word. A save mid-march goes on exactly. Again on the player's world (`FH_PLAYTEST_WORLD18`, else
build/logs/phone/world18.json above the checkout) when it is here."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world18():
    env = os.environ.get("FH_PLAYTEST_WORLD18")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world18.json"
        if p.exists():
            return str(p)
    return ""


def test_defend069():
    w = _world18()
    code, out = tool("check_defend069", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out
