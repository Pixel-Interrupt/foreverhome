"""0.72: the home's area grows over what the household builds (sim/systems/places.gd
`grow_areas`; playtest: "'The homestead' as an area defined on the map would be nice, that expands
as new stuff is built"), every village by the one rule, never into another place, derived and never
saved so an old world gets it on load and a reloaded world runs on the same; and what the household
knows of the other villages (sim/systems/known.gd; playtest: "a summary of what I've learned about
other villages in news"), only from what the player has heard or seen (game/tools/check_map072.gd).
Again on the player's world (`FH_PLAYTEST_WORLD072`, else the newest build/logs/phone/pull-*/world.json
above the checkout still on the home map, "0,1") when it is here."""
import json
import os
from pathlib import Path

from conftest import ROOT, tool


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD072")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        for p in reversed(pulls):   # 0.83.3: the newest pull still on the home map (no cell: before the atlas); the designer has since joined a village on another land, which has built nothing past its map area
            try:
                if json.loads(p.read_text()).get("cell", "0,1") == "0,1":
                    return str(p)
            except (OSError, ValueError):
                continue
        if pulls:
            return ""
    return ""


def test_map072():
    w = _playtest()
    code, out = tool("check_map072", *(["--playtest", w] if w else []), timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 19, out


def test_map072_markup():
    """The map areas are kept (`base`) and the static tables keyed by place read them."""
    game = ROOT / "game"
    assert '"base": Rect2i(' in (game / "sim" / "state" / "map.gd").read_text()
    assert "grow_areas(self, defs)" in (game / "sim" / "state" / "world.gd").read_text()
    assert 'place.get("base", place.area)' in (game / "sim" / "systems" / "land.gd").read_text()
    assert 'place.get("base", place.area)' in (game / "sim" / "systems" / "chronicle.gd").read_text()
    assert 'p.get("base", p.area)' in (game / "sim" / "systems" / "groups.gd").read_text()
