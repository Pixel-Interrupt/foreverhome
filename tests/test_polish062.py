"""0.62: polish from the player's playtest of 0.61 (their world: export205, day 205). On the real
screen (game/tools/ui_polish062_check.gd): tiny regard bars on Talk and the number on a person's
own sheet; the Trade sheet's verdict, table and Offer pinned over its lists, rows that never move
under a tap, holding + or − for the whole stack; Need you listing only what you could do; the
status line keeping its rows for a whole task; toasts saying where someone is from; the offer
sheet's warning before the third refusal; the palisade both ways and drawn as one; the felt boots'
icon. And the simulation's half (game/tools/check_polish062.gd): the north-south palisade placed,
raised and counted as a wall, old palisades as they were, and the lessons the player keeps turning
down put to rest. Once on a new world; again on the player's world when it is on this machine
(`FH_PLAYTEST_WORLD205`, else build/logs/phone/export205.json above the checkout)."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot, tool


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
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_polish062_check.gd", "--", "--world-dir", str(world_dir), timeout=1800)


def test_polish062_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_polish062_playtest_world(tmp_path):
    w = _world205()
    if not w:
        pytest.skip("The player's export205 isn't on this machine")
    shutil.copy(w, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_polish062_sim():
    w = _world205()
    code, out = tool("check_polish062", *(["--playtest", w] if w else []), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
