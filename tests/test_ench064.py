"""0.64: enchantments (game/sim/systems/enchant.gd): a spell laid on one thing carried, an hour's
working paid once in needs and twice a cast's strain on the land, lasting weeks then fading; the
four (Warmth-weave, Warding, Flame edge, Tireless), what each gives, worth in trade and gifts, the
save form (format 16), Maud's two and the two found in ruins, villagers in every tier
(game/tools/check_ench064.gd); and the screen (game/tools/ui_ench064_check.gd)."""
import json
from pathlib import Path

from conftest import ROOT, godot, tool

GAME = Path(__file__).resolve().parent.parent / "game"


def test_ench064():
    code, out = tool("check_ench064", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_ui_ench064(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_ench064_check.gd", "--", "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_the_format_bump_has_its_fixture():
    d = json.loads((ROOT / "fixtures" / "saves" / "v16_enchanted.json").read_text())
    assert d["format_version"] == 16
    pack = [s for e in d["entities"] for s in e.get("inventory", []) if "en" in s]
    stored = [s for st in d["structures"] for s in st.get("storage", []) if "en" in s]
    assert len(pack) >= 2 and len(stored) >= 1
    for s in pack + stored:
        assert set(s["en"]) == {"id", "until"} and isinstance(s["en"]["until"], int)


def test_enchantments_are_data():
    spells = json.loads((GAME / "data" / "spells" / "enchantments.json").read_text())["spells"]
    assert {s["id"] for s in spells} == {"warmth_weave", "warding", "flame_edge", "tireless"}
    hermit = json.loads((GAME / "data" / "config" / "mapgen.json").read_text())["mapgen"]["hermitage"]["spells"]
    assert "warmth_weave" in hermit and "warding" in hermit
    assert "flame_edge" not in hermit and "tireless" not in hermit
    # the rules are in code, keyed by what the data says: no enchantment's id in the system
    src = (GAME / "sim" / "systems" / "enchant.gd").read_text()
    for s in spells:
        assert f'"{s["id"]}"' not in src, s["id"]
