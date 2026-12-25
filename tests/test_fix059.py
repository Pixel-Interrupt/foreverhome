"""0.59: small fixes from the lead's 0.58.0 playtest on the player's phone (game/tools/ui_fix059_check.gd),
on the real screen, headless: names on the map that don't run together (and the folded map's),
a far place's band warning only for a refugee, counts that read right ("1 berry", "10 turnips"),
a nap's waking, the thirst hint, Put away naming only stores there are, Melee and Ranged in hand,
no sling wanted in winter with no thatch, the Do sheet's tabs staying put, Zoom in a fight (in the top bar), and
the folded map's zoom. Once on a new world; again on the player's day-172 world (world8) when it is on
this machine (`FH_PLAYTEST_WORLD8`, else build/logs/phone/world8.json above the checkout)."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot


def _world8():
    env = os.environ.get("FH_PLAYTEST_WORLD8")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world8.json"
        if p.exists():
            return str(p)
    return ""


def _run(world_dir):
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_fix059_check.gd", "--", "--world-dir", str(world_dir), timeout=900)


def test_fix059_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_fix059_playtest_world(tmp_path):
    w8 = _world8()
    if not w8:
        pytest.skip("The player's world8 isn't on this machine")
    shutil.copy(w8, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out
