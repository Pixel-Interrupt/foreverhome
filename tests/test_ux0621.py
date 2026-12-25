"""0.62.1: small things from the overnight phone playtest of 0.61 (build/logs/phone/findings063.md),
on the real screen with real taps (game/tools/ui_ux0621_check.gd): the Pack's Drop and the pile's
Take rows staying under the thumb; no Put away button with nothing to put away; a plan's row
saying what it still needs; a greyed Do row saying why; the tired hint and shut doors; "an old
guardian" and "their own limp"; a dead body's name upright; the hunger hint naming every food; a
d-pad tap being a step; a redrawn sheet taking taps within a fifth of a second; Talk's gifts under
one row; a pile's words. Once on a new world; again on the player's world when it is on this
machine (`FH_PLAYTEST_WORLD205`, else build/logs/phone/export205.json above the checkout)."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot


def _world205():
    env = os.environ.get("FH_PLAYTEST_WORLD205")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "export205.json"
        if p.exists():
            return str(p)
    return ""


def _run(world_dir):
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_ux0621_check.gd", "--", "--world-dir", str(world_dir), timeout=1800)


def test_ux0621_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_ux0621_playtest_world(tmp_path):
    w = _world205()
    if not w:
        pytest.skip("The player's export205 isn't on this machine")
    shutil.copy(w, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out
