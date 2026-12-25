"""0.70: the new crops, the ground's heart and rotation (game/tools/check_crops070.gd):
oats, rye, rice (in a paddy only), cabbage, onions and carrots; a field worn by its crops and more
by the same again, rested (0.79: no manure); harvests that feel the ground; villagers choosing what to sow
by the ground and the field's last crops in the bubble, the hourly tier, tier 3 and the day step;
a village's fields over years of a skip not wearing out; the new seed given once; saves. Again on
the player's world (world19, `FH_PLAYTEST_WORLD19`, else build/logs/phone/world19.json above the
checkout) when it is here. And on the real screen (game/tools/ui_crops070_check.gd)."""
import os
from pathlib import Path

from conftest import ROOT, godot, tool


def _world19():
    env = os.environ.get("FH_PLAYTEST_WORLD19")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world19.json"
        if p.exists():
            return str(p)
    return ""


def test_crops070():
    w = _world19()
    code, out = tool("check_crops070", *(["--playtest", w] if w else []), timeout=3600)
    assert code == 0 and "ALL PASS" in out, out


def test_crops070_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_crops070_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
