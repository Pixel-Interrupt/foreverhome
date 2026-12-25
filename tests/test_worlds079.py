"""0.79 Here Be Dragons (game/tools/check_worlds079.gd): a new world of summaries on a cylinder of
maps, walking off an edge onto the next, wrapping east-west and the world's ends north and south, a
summarised map built on first arrival and caught up, a map frozen when left and caught up on return
(with the away card), one file per map saved atomically with the newest complete winning, a crossing
that didn't finish undone, the band crossing, Leave band, a home on another map and leaving home, an
export carrying every map. Again with the designer's world (`FH_PLAYTEST_WORLD079`, else the newest
build/logs/phone/pull-*/world.json above the checkout) when it is here: brought onto the cylinder,
Oxley a village on the map to the east, walked to, razed, and its far place gone."""
import json
import os
import re
from pathlib import Path

from conftest import GAME, ROOT, tool


def _playtest():
    env = os.environ.get("FH_PLAYTEST_WORLD079")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        for p in reversed(pulls):   # 0.83.3: the newest pull still on the home map ("0,1"); the designer has since moved on to another land
            try:
                if json.loads(p.read_text()).get("cell") == "0,1":
                    return str(p)
            except (OSError, ValueError):
                continue
        if pulls:
            return ""
    return ""


def test_worlds079():
    w = _playtest()
    code, out = tool("check_worlds079", *(["--playtest", w] if w else []), timeout=3600)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 16, out
    assert "SCRIPT ERROR" not in out, out   # (0.80: a young world's new land founded at a negative clock)


def test_worlds079_format_and_files():
    """The format bump has its fixture and its migration; the save layout's files are named where
    the pull and the store expect them; the atlas script is warmed."""
    migrate = (GAME / "sim" / "save" / "migrate.gd").read_text()
    assert int(re.search(r"const LATEST := (\d+)", migrate).group(1)) >= 17
    assert "_v16_to_v17" in migrate
    fx = json.loads((ROOT / "fixtures" / "saves" / "v17_cylinder.json").read_text())
    assert fx["format_version"] == 17 and fx["cell"] == "0,1"
    assert all("map" in p and "v" in p for p in fx["far"]["places"])
    store = (GAME / "sim" / "save" / "store.gd").read_text()
    assert 'const ATLAS := "atlas.json"' in store and 'const MAPS := "maps"' in store
    deploy = (ROOT / "scripts" / "deploy.sh").read_text()
    assert "world/atlas.json" in deploy and "files/world/maps" in deploy
    assert '"res://sim/systems/atlas.gd"' in (GAME / "sim" / "core" / "lazy.gd").read_text()
