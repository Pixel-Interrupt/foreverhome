"""0.70: cows and pigs (game/tools/check_cattle070.gd): cows give milk, eat three times a
goat's hay and are dear, slaughter for beef and three hides; cheese, butter and leather; villagers make
cheese and tan hides at the rack; pigs forage only near the woods, eat what rots in the stores and
breed in litters; no manure and no mucking out (0.79); villagers cull in the
bubble, the hourly tier and the day step, never the player's beasts; feral cows and pigs; map
villages keep them, and older worlds (the fixtures, and the player's world when it is here) gain
them once on load and go on."""
import os
from pathlib import Path

from conftest import ROOT, tool


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD070")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world19.json"
        if p.exists():
            return str(p)
    return ""


def test_cattle070():
    args = ["--fixtures", str(ROOT / "fixtures" / "saves")]
    if _playtest():
        args += ["--playtest", _playtest()]
    code, out = tool("check_cattle070", *args, timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_cattle070_screen(tmp_path):
    from conftest import godot
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_cattle070_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
