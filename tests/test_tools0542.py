"""0.54.2: tools in tiers (game/tools/check_tools0542.gd): no ore without a pickaxe, a stone one
at half the pace, an iron one at full; the same for the axes and felling; a hoe and a sickle make
field work quicker; stone tools from nothing iron; one tool held at a time, taken up by the work;
villagers fetch their household's tools from the store (the abstract tiers, and a walk in the
bubble); a household makes the tool its work wants (the chore board's want) and a smith forges an
iron one for the stone; the day step and the hourly tier keep mining; saves; older worlds' smiths
get a stone pickaxe once."""
import json

from conftest import GAME, ROOT, godot, tool


def test_tools0542():
    code, out = tool("check_tools0542", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 15, out


def test_tools0542_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_tools0542_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out


def test_tools0542_data():
    items = {d["id"]: d for d in json.loads((GAME / "data" / "items" / "tools.json").read_text())["items"]}
    assert set(items) == {"stone_axe", "stone_pickaxe", "pickaxe", "stone_hoe", "hoe", "stone_sickle", "sickle",
                          "stone_rod", "iron_rod", "stone_hammer", "hammer", "snare", "fish_trap", "net",
                          "steel_pickaxe", "steel_hoe", "steel_sickle", "steel_hammer"}   # 0.64: the fishing rods; 0.85: hammers; 0.91: the snare; 1.1: the fish trap and the net; 1.2: steel
    for it in items.values():
        if it["id"] == "stone_axe":   # 0.93 (playtest: "can't equip stone axe as weapon"): a tool you can also fight with
            assert it["tags"] == ["tool", "weapon"] and "weapon" in it, it["id"]
        else:
            assert it["tags"] == ["tool"] and "weapon" not in it, it["id"]
        assert (GAME / "art" / "icons" / (it["icon"] + ".png")).exists(), it["id"]
    smithing = {d["id"]: d for d in json.loads((GAME / "data" / "processes" / "smithing.json").read_text())["processes"]}
    assert smithing["mine_ore"]["requires"]["tool_any"] == {"steel_pickaxe": 0.85, "pickaxe": 1.0, "stone_pickaxe": 2.0}   # 1.2: steel, quicker than iron
    assert "tool_any" not in smithing["quarry_stone"].get("requires", {}), "stone stays bootstrappable"
    made = {d["id"]: d for d in json.loads((GAME / "data" / "processes" / "tools.json").read_text())["processes"]}
    for pid, d in made.items():
        if pid == "make_snare":   # 0.91: a snare from a pole, anywhere, by anyone (0.96: and a rope)
            assert "requires" not in d and [i["item"] for i in d["inputs"]] == ["poles", "rope"], pid
        elif pid in ("make_fish_trap", "knot_net", "knot_reed_net"):   # 1.1: made by hand, anywhere, by anyone
            assert "requires" not in d and {i["item"] for i in d["inputs"]} <= {"poles", "rope", "thatch"}, pid
        elif pid.startswith("make_stone_"):
            line = {"rope"} if pid == "make_stone_rod" else set()   # 0.64: a rod wants a line (0.87: reed rope, not linen thread)
            assert "requires" not in d and {i["item"] for i in d["inputs"]} <= {"stone", "poles"} | line, pid
        elif pid.startswith("forge_steel_"):   # 1.2: steel only from a master smith (1.3, steel_level_30: smithing 30)
            assert d["requires"] == {"station": "forge", "taught": True, "skill_level": 30}, pid
        else:
            assert d["requires"] == {"station": "forge", "taught": True}, pid
