"""0.84 (folk): new lands fed and sized, raids with teeth from strength, fantasy village names, and
villagers who cook their meals (game/tools/check_folk084.gd).

A land built on the last day of summer starts with villages filled to between 0.4 and 0.85 of their
beds and fed for the season; the provision runs through the year with no step; the desperate dare a
raid only after days of hunger and rarely; war parties come from armed villages, likelier against a
richer target, travel together and rest after; village names come in elvish, dwarvish and orcish
styles as well as the English ones, by the village's people, unique across the world; an atlas from
before is restyled once (far places' villages kept); Strike Out suggests them; a household with grain,
water and a lit hearth cooks porridge for the day and no more."""
import json
import re

from conftest import GAME, tool

# Proper nouns (and telling fragments) from Tolkien, Elder Scrolls, Warcraft and D&D settings that no
# generated village name may contain.
BANNED = [
    "mordor", "gondor", "rohan", "rivendell", "lothlorien", "lorien", "moria", "erebor", "isengard",
    "minas", "osgiliath", "edoras", "khazad", "mirkwood", "shire", "esgaroth", "barad", "orthanc",
    "umbar", "harad", "angmar", "eregion", "lindon", "mithlond", "gondolin", "nargothrond", "doriath",
    "beleriand", "valinor", "numenor", "whiterun", "riften", "windhelm", "markarth", "falkreath",
    "morthal", "dawnstar", "winterhold", "skyrim", "morrowind", "vvardenfell", "cyrodiil", "orgrimmar",
    "stormwind", "ironforge", "darnassus", "undercity", "silvermoon", "exodar", "dalaran", "lordaeron",
    "quelthalas", "azeroth", "kalimdor", "northrend", "zuldrak", "menzoberranzan", "waterdeep", "baldur",
    "neverwinter", "candlekeep", "drannor", "luskan", "gauntlgrym", "khaz", "thalas", "morgul", "burz",
    "rassil", "karak", "zul", "grom", "dun",
]
VOWELS = set("aeiouy")


def _names(style: dict, new: bool) -> list:
    out = []
    for h in style["heads"]:
        for t in style["tails"]:
            if h[-1].lower() == t[0].lower():
                continue
            if new and h[-1].lower() in VOWELS and t[0].lower() in VOWELS:
                continue
            out.append(h + t)
    return out


def test_folk084_names_data():
    """Every style is its own: no English head or tail, no famous place name, no name in two styles."""
    cfg = json.loads((GAME / "data" / "config" / "world.json").read_text())
    vn = next(v for v in _walk(cfg) if isinstance(v, dict) and "heads" in v and "styles" in v)
    en_heads = {h.lower() for h in vn["heads"]}
    en_tails = {t.lower() for t in vn["tails"]}
    assert set(vn["styles"]) >= {"elvish", "dwarvish", "orcish"}
    seen = {}
    for name, st in vn["styles"].items():
        if name == "norse":   # 0.93: Norse gave English its holt and by (check_names093 holds Norse)
            continue
        assert not ({h.lower() for h in st["heads"]} & en_heads), name
        assert not ({t.lower() for t in st["tails"]} & en_tails), name
        assert st["peoples"], name
        ns = _names(st, True)
        assert len(ns) >= 200, (name, len(ns))
        for n in ns:
            low = n.lower()
            assert not any(low.startswith(h) for h in en_heads), n
            for b in BANNED:
                assert b not in low, (n, b)
            assert re.fullmatch(r"[A-Z][a-z]+", n), n
            assert low not in seen, (n, name, seen.get(low))
            seen[low] = name


def _walk(d):
    yield d
    if isinstance(d, dict):
        for v in d.values():
            yield from _walk(v)
    elif isinstance(d, list):
        for v in d:
            yield from _walk(v)


def test_folk084():
    code, out = tool("check_folk084", timeout=2400)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out


def test_folk084_wiring():
    """War parties are warmed and run every day in every path; the atlas is restyled on load; the
    meal is cooked in the bubble, the hourly tier and the day step."""
    lazy = (GAME / "sim" / "core" / "lazy.gd").read_text()
    assert '"res://sim/systems/forays.gd"' in lazy
    for f in ["sim/sim.gd", "sim/systems/chronicle.gd", "sim/systems/night.gd"]:
        assert 'forays.gd").day(world, defs)' in (GAME / f).read_text(), f
    assert "Atlas.restyle(w, defs)" in (GAME / "sim" / "save" / "store.gd").read_text()
    ai = (GAME / "sim" / "systems" / "ai.gd").read_text()
    assert '"cook_meal":  # 0.84 (folk)\n\t\t\t_preserve(world, defs, e, true)' in ai
    assert '"cook_meal"' in (GAME / "sim" / "systems" / "tiers.gd").read_text()
    assert 'preserve.gd").meal_day(world, defs, e, home, store)' in (GAME / "sim" / "systems" / "chronicle.gd").read_text()
