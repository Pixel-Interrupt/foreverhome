"""0.59: services (game/sim/systems/services.gd): offer yourself to a village as healer, hunter,
builder, smith or caster; what it needs is read off it, the pledge is kept by the real work, paid
in regard by urgency x worth and sometimes goods from its stores; villagers serve neighbours by the
same rules; `served {place, kind, by}` for reputation (game/tools/check_serv059.gd); the offer on
the real screen (game/tools/ui_serv059_check.gd)."""
import json
import os
import re
from pathlib import Path

from conftest import godot, tool

GAME = Path(__file__).resolve().parent.parent / "game"
# The player's day-172 world (0.58.0), wherever the checkout sits (a worktree or the main tree)
WORLD8 = next((p / "build" / "logs" / "phone" / "world8.json" for p in Path(__file__).resolve().parents
               if (p / "build" / "logs" / "phone" / "world8.json").exists()), Path("/nonexistent"))


def test_serv059():
    args = []
    w8 = Path(os.environ.get("FH_WORLD8", str(WORLD8)))
    if w8.exists():
        args = ["--world8", str(w8)]
    code, out = tool("check_serv059", *args, timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_ui_serv059(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_serv059_check.gd", "--", "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_services_draw_only_on_the_worlds_rng_and_load_nothing_in_the_hot_path():
    src = (GAME / "sim" / "systems" / "services.gd").read_text()
    assert not re.search(r"(?<!rng\.)\brand[if]\(|randomize\(|RandomNumberGenerator", src)
    assert "load(" not in src.replace("Lazy.l(", "").replace("preload(", "")


def test_the_numbers_are_data():
    cfg = json.loads((GAME / "data" / "config" / "services.json").read_text())["services"]
    schema = (GAME / "sim" / "defs" / "schema.gd").read_text()
    block = schema.split('"services": {', 1)[1].split("\n\t},", 1)[0]
    for key in cfg:
        assert f'"{key}"' in block or f'"?{key}"' in block, key
    for kind in ("healer", "hunter", "builder", "smith", "caster"):
        assert f"hours_{kind}" in cfg


def test_nothing_at_night():
    # the serving hour is by day, and the night's turn doesn't call it (the phone's nights are full)
    cfg = json.loads((GAME / "data" / "config" / "services.json").read_text())["services"]
    assert 6 <= cfg["serve_hour"] <= 18
    assert "services" not in (GAME / "sim" / "systems" / "night.gd").read_text()
