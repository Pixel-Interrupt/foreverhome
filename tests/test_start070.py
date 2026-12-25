"""0.70: where a new character starts, and a couple in every village (game/tools/check_start070.gd,
ui_start070_check.gd; sim/systems/couples.gd, start_cards.gd, Newcomer.arrive's place). Every
village of a new world has a couple of parent age (the made map lays its first two as partners;
the pass at founding covers any other map); an old world's villages are given one once on load
(two free adults paired, never kin or the player, else a partner or a couple from away, each
needing a bed); a new character starts at the village chosen, one of its people with a bed (a tent
with none free), after a death, a new playthrough or a skip; each village's card has its people,
food, ways and dangers. Again on the player's world (world19, `FH_PLAYTEST_WORLD19`, else
build/logs/phone/world19.json above the checkout) when it is here."""
import os
from pathlib import Path

from conftest import ROOT, godot, tool


def _world19():
    env = os.environ.get("FH_PLAYTEST_WORLD19")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world19.json"
        if p.exists():
            return str(p)
    return ""


def test_start070():
    w = _world19()
    code, out = tool("check_start070", *(["--playtest", w] if w else []), timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 17, out


def test_start070_on_the_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_start070_check.gd", "--",
                      "--world-dir", str(tmp_path), "--new-world", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out


def test_start070_markup():
    """A new character is never sent off with no say in where (the confirm went: the picker)."""
    main = (ROOT / "game" / "view" / "main.gd").read_text()
    assert "They have no place here yet: they must be taken in." not in main
    assert '_open_start_picker("Where do you start?"' in main
    assert "Lazy.l(\"res://sim/systems/couples.gd\").populate(w, defs, false)" in (ROOT / "game" / "sim" / "save" / "codec.gd").read_text()
