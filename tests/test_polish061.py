"""0.61: polish from the player's phone playtests of 0.60 (game/tools/ui_polish061_check.gd), on the
real screen, headless: a hearth glowing close round its door, snow only below freezing, a hunted
rabbit's escape said, Hunt naming the animal's drops and the bow carried, the pad pushing into water
running no time and saying so, and the Build tab's raise rows placed and keeping their scroll. Once
on a new world; again on the player's world12 when it is on this machine (`FH_PLAYTEST_WORLD12`,
else build/logs/phone/world12.json above the checkout)."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot


def _world12():
    env = os.environ.get("FH_PLAYTEST_WORLD12")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world12.json"
        if p.exists():
            return str(p)
    return ""


def _run(world_dir):
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_polish061_check.gd", "--", "--world-dir", str(world_dir), timeout=1800)


def test_polish061_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_polish061_playtest_world(tmp_path):
    w12 = _world12()
    if not w12:
        pytest.skip("The player's world12 isn't on this machine")
    shutil.copy(w12, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out
