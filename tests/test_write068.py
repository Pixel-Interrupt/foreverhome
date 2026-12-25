"""0.68: calligraphy, hemp, paper and ink, written plans and the plan trade
(game/tools/check_write068.gd): hemp sown in spring, cut at summer's end, retted in water (and
rotted if left), beaten and formed into paper; ink from berries; rope two ways; a plan written,
and spoiled at a low hand with the paper and ink gone; read and used up; plans of different things
kept apart, traded and saved; villagers retting, making paper and writing in every tier;
households reading what they hold; a trader carrying a plan to where someone learns it; scribes
once a world; older worlds' writings made plans. Again on the player's world (world17,
`FH_PLAYTEST_WORLD17`, else build/logs/phone/world17.json above the checkout) when it is here.
And on the real screen (game/tools/ui_write068_check.gd)."""
import os
from pathlib import Path

from conftest import ROOT, godot, tool


def _world17():
    env = os.environ.get("FH_PLAYTEST_WORLD17")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world17.json"
        if p.exists():
            return str(p)
    return ""


def test_write068():
    w = _world17()
    code, out = tool("check_write068", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_write068_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_write068_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
