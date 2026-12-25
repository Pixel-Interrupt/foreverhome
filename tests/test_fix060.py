"""0.60: small fixes from the lead's 0.59.0 playtest (game/tools/ui_fix060_check.gd), on the real
screen, headless: the season card's year is the top bar's; one chevron on Need you's "How you come
to know"; "the hermitage" mid-sentence; no cancelling another household's plan (and the command
refuses it); names drawn over every sprite, under every HUD layer and hidden in the HUD's gaps; the Trade sheet's row staying under the finger after a
+; repeated deeds merged on the away card; no stale Next chip (asleep, an offer answered); the
folded map's zoom label wholly visible; one xp whisper a skill every 1.5 s; the hunger hint saying
where food is. Once on a new world; again on the lead's day-181 world
(world11) when it is on this machine (`FH_PLAYTEST_WORLD11`, else build/logs/phone/world11.json
above the checkout)."""
import os
import shutil
from pathlib import Path

import pytest

from conftest import ROOT, godot


def _world11():
    env = os.environ.get("FH_PLAYTEST_WORLD11")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world11.json"
        if p.exists():
            return str(p)
    return ""


def _run(world_dir):
    return godot("--fixed-fps", "60", "--script", "res://tools/ui_fix060_check.gd", "--", "--world-dir", str(world_dir), timeout=900)


def test_fix060_new_world(tmp_path):
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out


def test_fix060_played_world(tmp_path):
    w11 = _world11()
    if not w11:
        pytest.skip("the lead's world11 isn't on this machine")
    shutil.copy(w11, tmp_path / "world.json")
    code, out = _run(tmp_path)
    assert code == 0 and "ALL PASS" in out, out
