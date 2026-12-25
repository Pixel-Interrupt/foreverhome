"""0.69.1 (branch fixb0691): the designer's minor notes after 0.68.1 (game/tools/check_fixb0691.gd):
a knife kept in the armoury and the tool slot never emptying the hand; a teacher staying out a
practice round; tower shields (heavy, two points, more shots blocked; learned, traded; a shield wall's
and a ring's front take them from the armoury, a skirmish's archers a longbow); a forge going out
stopping the work at once with the round kept; spell scrolls from ruins, read at a spell's price,
written only very hard, worth a great deal; burying where they lie; lessons offered only by the
close; a little crafting from taking things down; deathcap findable on wooded banks. Again on the
player's world (world18, `FH_PLAYTEST_WORLD18`, else build/logs/phone/world18.json above the
checkout) when it is here. And on the real screen (game/tools/ui_fixb0691_check.gd): a grubbed
berry bush repainted as grass, the knife's Equip choice, the burial row, the scroll rows."""
import os
from pathlib import Path

from conftest import ROOT, godot, tool


def _world18():
    env = os.environ.get("FH_PLAYTEST_WORLD18")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world18.json"
        if p.exists():
            return str(p)
    return ""


def test_fixb0691():
    w = _world18()
    code, out = tool("check_fixb0691", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_fixb0691_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_fixb0691_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_fixb0691_markup():
    game = ROOT / "game"
    main = (game / "view" / "main.gd").read_text()
    # the worked-out ground is repainted before the player-only filter (it names nobody)
    assert main.index('"worked_out":') < main.index("if not ev.who.has(pc.id):")
    assert "func _open_equip_choice(" in main and "_both_ways(item)" in main
    assert "Graves.PLAIN_PROCESS" in main
