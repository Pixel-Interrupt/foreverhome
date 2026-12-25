"""0.67 "Bands": formations and the fully automatic fight (game/tools/check_form067.gd). Six
formations as data, laid out as drawn; a shield wall keeps its archers behind its front across the
rounds; skirmishers stand in front and fall back behind the melee as the foe closes; the player, not
leading, ends in their place with no input; no walk or d-pad command from the player mid-fight; a
fight from an old save is fought exactly as Loose and the next one is chosen for; leaders choose by
the ground, who they have and their nature; the wedge drives at the other side's leader; a fight in
formation saved and loaded goes on byte for byte; who leads whom; the Arena's formations. Again on
the newest phone world (world15, `FH_PLAYTEST_WORLD15`, else build/logs/phone/world15.json above the
checkout) when it is here: an old world loads with no formation anywhere and goes on."""
import os
from pathlib import Path

from conftest import ROOT, GAME, tool


def _world15():
    env = os.environ.get("FH_PLAYTEST_WORLD15")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world15.json"
        if p.exists():
            return str(p)
    return ""


def test_form067():
    w = _world15()
    code, out = tool("check_form067", *(["--playtest", w] if w else []), timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out


def test_combat_asks_the_formation_first():
    # The formation's round comes before Team's ways (and after the palisade's), for everyone.
    src = (GAME / "sim" / "systems" / "combat.gd").read_text()
    body = src[src.index("static func _person_round"):src.index("static func _cover_round")]
    assert body.index("_cover_round(world, defs, e") < body.index("Lazy.l(FORMATIONS).round(") < body.index("Lazy.l(TEAM).round(")


def test_no_walking_by_hand_in_a_fight():
    src = (GAME / "sim" / "core" / "commands.gd").read_text()
    line = next(l for l in src.splitlines() if l.startswith("const FIGHT_STILL := ["))
    for cmd in ("walk_to", "walk_dir", "board", "leave_raft"):   # (0.77 adds set_heading and take_aboard)
        assert f'"{cmd}"' in line, line
    assert 'if cmd.get("type", "") in FIGHT_STILL and not cmd.get("ai", false) and not pc.combat.is_empty():' in src
