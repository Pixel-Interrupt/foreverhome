"""0.60 on the screen: a gear tile's grade is a glow round its frame (green good, blue-violet
fine, none plain) instead of two diamonds; armour a shield a point and warmth a flame about every
3 along its bottom; weapon dice kept; the exact numbers in the card; Help's key; nothing past the
screen's edge (game/tools/ui_gear060_check.gd). Once on a new world; again on the playtest world
(world10) when it is on this machine (`FH_PLAYTEST_WORLD10`, else build/logs/phone/world10.json
above the checkout)."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot


def _world10():
    env = os.environ.get("FH_PLAYTEST_WORLD10")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world10.json"
        if p.exists():
            return str(p)
    return ""


def _run(world_dir):
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_gear060_check.gd", "--", "--world-dir", str(world_dir), timeout=900)


def test_gear060_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_gear060_playtest_world(tmp_path):
    w10 = _world10()
    if not w10:
        pytest.skip("the playtest world10 isn't on this machine")
    shutil.copy(w10, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out
