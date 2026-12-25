"""0.65 villagers and the handcart (game/tools/check_cart065.gd, game/sim/systems/carts.gd): the
player can make one (the Craft row greyed with its reason; crafting 8 a mid-game goal); a household
with a lot to haul wants one and makes it (bubble, hourly tier, day step) or wants to buy it; a
villager with more than two runs to carry takes the household's cart from a store, brings more a
trip and puts it back; not for a small load; never from the player's pack; the hourly tier carries
a cart's load at its pace; the day step's heavy work is quicker with one at home; a save mid-haul
reloads exactly."""
import json

from conftest import GAME, tool


def test_cart065():
    code, out = tool("check_cart065", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 11, out


def test_cart065_data():
    items = {}
    for f in (GAME / "data" / "items").glob("*.json"):
        for d in json.loads(f.read_text())["items"]:
            items[d["id"]] = d
    assert items["handcart"]["carry_mult"] == 4
    procs = {}
    for f in (GAME / "data" / "processes").glob("*.json"):
        for d in json.loads(f.read_text())["processes"]:
            procs[d["id"]] = d
    mh = procs["make_handcart"]
    assert mh["requires"]["skill_level"] == 8 and mh["outputs"][0]["item"] == "handcart"
    far = json.loads((GAME / "data" / "config" / "far.json").read_text())["far"]
    assert any(m["item"] == "handcart" for m in far["kinds"]["market"]["makes"]), "a market town's trader sells one"


def test_cart065_every_tier_has_the_arm():
    # an AI goal with no arm in Tiers.step is an idle hour away from the player
    sim = GAME / "sim" / "systems"
    assert '"make_cart":' in (sim / "tiers.gd").read_text()
    assert '"make_cart":' in (sim / "ai.gd").read_text()
    chron = (sim / "chronicle.gd").read_text()
    assert "Carts.member_day" in chron and "Carts.day_mult" in chron
    assert '"make_cart"' in (GAME / "view" / "map_view.gd").read_text()
