"""0.68: the Arena playtest's second round (game/tools/check_arena068.gd): a band coming to attack
into archers gathers out of their reach and goes in together (in the Arena and out in the world:
the same rule), a timid band stands off and then comes, nothing changes with nobody shooting; the
band made to meet the side (bows and shields against archers, kit not all alike); each person's
stance for the match on their copy only; the card counts what a ward really stopped and what each
received; a beaten side gives up. Again on the player's world (world17, `FH_PLAYTEST_WORLD17`, else
build/logs/phone/world17.json above the checkout) when it is here."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _world17():
    env = os.environ.get("FH_PLAYTEST_WORLD17")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world17.json"
        if p.exists():
            return str(p)
    return ""


def test_arena068():
    w = _world17()
    code, out = tool("check_arena068", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 9, out


def test_arena068_markup():
    """The setup's row opens the stance (no longer flips the switch); the zoom is set once."""
    game = ROOT / "game"
    view = (game / "view" / "arena_view.gd").read_text()
    assert '"act": func(): open_stance_for(id)' in view
    assert "sw.button_pressed = not sw.button_pressed" not in view
    mv = (game / "view" / "map_view.gd").read_text()
    assert "auto_zoom = false   # 0.68" in mv
