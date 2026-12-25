"""0.93: naming cultures (game/tools/check_names093.gd) and the Oxford comma (check_commas093.gd).

Six cultures, names only: Saxon, Gaelic, Norse, Elvish, Orcish, Dwarven. Every village has one (a
made map's by its kind, a founded one its founder's, an older world's by its name, once, nobody
renamed); a child is named by the village they're born in; far folk by their home's; the new world's
suggestions go through them all. Every Help page's lists take the serial comma."""
import json
import os

from conftest import GAME, tool

BANNED = ["durin", "thorin", "balin", "dwalin", "gimli", "gloin", "bombur", "bofur", "dain", "thrain", "thror",
          "azog", "gorbag", "shagrat", "ugluk", "grishnakh", "elrond", "galadriel", "legolas", "arwen", "luthien",
          "feanor", "thrall", "garrosh", "muradin", "bruenor", "magni", "bolg"]


def test_names093_data():
    d = json.load(open(os.path.join(GAME, "data", "config", "tongues.json")))["tongues"]
    assert d["order"] == ["saxon", "gaelic", "norse", "elvish", "orcish", "dwarven"]
    seen = {}
    for t in d["order"]:
        for n in d["list"][t]["names"]:
            assert n.lower() not in seen, (n, seen.get(n.lower()), t)
            seen[n.lower()] = t
            if t in ("norse", "elvish", "orcish", "dwarven"):
                assert not any(b in n.lower() for b in BANNED), n


def test_names093():
    args = []
    world = os.environ.get("FH_PLAYTEST_WORLD093", "")
    if world and os.path.exists(world):
        args = ["--playtest", world]
    code, out = tool("check_names093", *args, timeout=1800)
    assert code == 0 and "ALL PASS" in out, out[-4000:]


def test_commas093():
    code, out = tool("check_commas093", timeout=900)
    assert code == 0 and "ALL PASS" in out, out[-4000:]
