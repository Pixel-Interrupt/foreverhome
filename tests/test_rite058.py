"""0.58: tending the land is a spell (Tend the land: known to anyone with the magic skill, nothing
to learn, a channel then a little of everything, no strain, never awry, once a day a place; only
mages tend, in every tier), and smoother nights (game/tools/check_rite058.gd); the Magic tab, the
status line and the motes on the real screen (game/tools/ui_rite058_check.gd)."""
from pathlib import Path

from conftest import godot, tool

GAME = Path(__file__).resolve().parent.parent / "game"


def test_rite058():
    code, out = tool("check_rite058", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_ui_rite058(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_rite058_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_the_old_rite_is_gone():
    # 0.58: the process keep_rite is retired for the spell; nothing in the sim or the data may
    # still offer it (a save that was at it loads: check_rite058 holds that).
    assert not (GAME / "data" / "processes" / "rites.json").exists()
    for p in list((GAME / "sim").rglob("*.gd")) + list((GAME / "data").rglob("*.json")):
        assert "keep_rite" not in p.read_text() or p.name in ("codec.gd", "strain.gd"), p


def test_the_motes_use_the_views_clock():
    # The tending's motes are drawn from the view's clock and the world's state only: no random.
    src = (GAME / "view" / "map_fx.gd").read_text()
    body = src.split("func _tend_motes(", 1)[1].split("\nfunc ", 1)[0]
    assert "randf" not in body and "randi" not in body and "rng" not in body
    assert "_t " in body or "_t*" in body or "_t *" in body
