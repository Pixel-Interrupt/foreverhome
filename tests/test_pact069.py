"""0.69: pacts and fealty (game/tools/check_pact069.gd, sim/systems/pacts.gd). Both kinds, any
village, made each way: the player (heading home) offers protection, asks it, allies, demands; a
head asks under threat, having heard of the player, and in thanks (a petition); a strong NPC head
offers the player's village protection (parity); NPC heads make pacts among themselves over a skip.
A week's tithe walked by one of theirs to the protector's stores through the ledger (in the bubble,
away from it, at once in a skip); a light one builds regard, a heavy one resentment. Coercion
yielded to and refused by strength, with a tyrant's name and grudges. Each ending: honest, under
threat, a broken word (twice, or a tithe withheld), revolt, poached. A save mid-pact goes on
exactly; the player's world (world18, `FH_PLAYTEST_WORLD18`, else build/logs/phone/world18.json
above the checkout) loads, takes a pact and goes on."""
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


def test_pact069():
    w = _world18()
    code, out = tool("check_pact069", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 21, out
