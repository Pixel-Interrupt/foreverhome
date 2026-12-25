"""0.63: UI fixes from a playtest of 0.62 (build/logs/phone/findings063.md, branch ui063).
The screen (game/tools/ui_fix063_check.gd): Do -> Magic mends someone beside you; Talk's tabs keep
their place; the night's picture follows where you sleep and the season; holding Take opens the
how-many picker; storing the last of something at a store keeps the rows put; a tent is made once;
a plan beside you comes first; diagonal to a plan, Work on it; a held pad stops where the raft
grounds; standing in a tent shows it. Once on a new world, again on the player's day-235 world when
it is on this machine (`FH_PLAYTEST_WORLD235`, else build/logs/phone/export_fight0621.json above the
checkout). The simulation's half (game/tools/check_ui063.gd): a raft under a bridge, grounding,
what is in the way, either plan beside you."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot


def _world235():
    env = os.environ.get("FH_PLAYTEST_WORLD235")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "export_fight0621.json"
        if p.exists():
            return str(p)
    return ""


def _run(world_dir):
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_fix063_check.gd", "--", "--world-dir", str(world_dir), timeout=1800)


def test_ui_fix063_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_ui_fix063_playtest_world(tmp_path):
    w = _world235()
    if not w:
        pytest.skip("The player's day-235 export isn't on this machine")
    shutil.copy(w, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_check_ui063():
    code, out = godot("--script", "res://tools/check_ui063.gd", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
