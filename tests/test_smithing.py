"""Smithing and tools (Slice 6, piece S): rock and ore on the map, quarrying, mining,
charcoal, the forge, the axe and felling, Orrin's teaching, the iron spear, the AI, the
settlement tier and the day step making a settlement's axe, an old world loading
(game/tools/check_smithing.gd); the map script draws what is shipped; the data says what
the check assumes."""
import importlib.util
import json
import shutil

from conftest import GAME, ROOT, tool


def test_smithing():
    code, out = tool("check_smithing", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out


def test_map_script_draws_the_shipped_terrain(tmp_path):
    """make_slice_map.py, run into a scratch folder, draws exactly terrain.txt (so the
    shipped map is what the script says, and its asserts hold: every place, structure,
    outcrop and the spawn reachable, nobody starting on rock)."""
    spec = importlib.util.spec_from_file_location("make_slice_map", ROOT / "scripts" / "make_slice_map.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    shipped = GAME / "data" / "maps" / "slice_region"
    shutil.copy(shipped / "map.json", tmp_path / "map.json")
    mod.OUT = tmp_path
    mod.main()
    assert (tmp_path / "terrain.txt").read_text() == (shipped / "terrain.txt").read_text()


def _defs(kind, name):
    return {d["id"]: d for d in json.loads((GAME / "data" / kind / name).read_text())[kind]}


def test_smithing_data():
    processes = _defs("processes", "smithing.json")
    # 0.54.2: either axe, the stone one slower (tools in tiers); 1.2: steel quicker than iron
    assert processes["fell_timber"]["requires"] == {"terrain_tag": "forest", "tool_any": {"steel_axe": 0.85, "axe": 1.0, "stone_axe": 1.4, "handaxe": 2.0}}
    for pid in ("smelt_iron", "forge_axe", "forge_knife", "forge_spear"):
        assert processes[pid]["requires"] == {"station": "forge", "taught": True}, pid
        assert processes[pid]["skill"] == "smithing", pid
    assert processes["quarry_stone"]["requires"]["terrain_tag"] == "rock"
    assert processes["mine_ore"]["requires"]["terrain_tag"] == "ore"
    assert processes["make_charcoal"]["requires"] == {"station": "fire", "also_station": "smelter"}   # 1.3: at a smelter too
    smithing = _defs("skills", "starter.json")["smithing"]
    assert smithing["taught_gated"] and smithing["teaching_hours_to_unlock"] == 24
    terrain = _defs("terrain", "slice.json")
    # 1.2 (ground_wreck): rock may be dug out to spoil, so it carries `dig` too
    assert not terrain["rock"]["walkable"] and terrain["rock"]["tags"] == ["rock", "dig"]
    assert terrain["ore_outcrop"]["walkable"] and terrain["ore_outcrop"]["move_cost"] == 2
    assert terrain["ore_outcrop"]["tags"] == ["rock", "ore"]
    items = _defs("items", "metal.json")
    assert items["iron_spear"]["weapon"]["damage"] == "d10"
    # 0.42 (arms): the axe is still the felling tool, and now a two-handed cleaving weapon too
    assert "tool" in items["axe"]["tags"] and "weapon" in items["axe"]["tags"]
    assert items["axe"]["weapon"]["damage"] == "d10" and "cleave" in items["axe"]["weapon"].get("traits", [])
    assert items["charcoal"]["properties"]["lamp_fuel"] == 2 and "fuel" not in items["charcoal"]["properties"]   # 1.3: only the standing lantern burns it
    forge = _defs("structures", "smithing.json")["forge"]
    assert forge["station_tags"] == ["forge", "fire"] and "burns" in forge
    assert {i["item"]: i["qty"] for i in forge["build"]["inputs"]} == {"stone": 20, "poles": 4}


def test_map_cast_smiths():
    m = json.loads((GAME / "data" / "maps" / "slice_region" / "map.json").read_text())["map"]
    assert any(s["type"] == "forge" for s in m["structures"]), "Brackenford has a forge"
    orrin = next(p for p in m["people"] if p["id"] == "orrin")
    assert orrin["skills"].get("smithing", 0) >= 1
    store = next(s for s in m["stores"] if s["at"] == [197, 116])
    assert any(i["item"] == "iron" for i in store["items"]), "Orrin's store holds iron to start"
    rows = (GAME / "data" / "maps" / "slice_region" / "terrain.txt").read_text().splitlines()
    assert sum(r.count("%") for r in rows) >= 60, "the outcrops are drawn"
