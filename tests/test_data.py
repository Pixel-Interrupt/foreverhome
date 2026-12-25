"""The data layer: the shipped data loads, every kind of mistake is caught with a useful
message, and new content (a food, a bond type) needs no code (slice criterion 4)."""
import json
import shutil

import pytest

from conftest import GAME, tool


def test_shipped_data_is_valid():
    code, out = tool("check_data")
    assert code == 0, out
    assert "OK " in out


def counts(out):
    """The per-kind definition counts check_data prints after OK."""
    return json.loads(out.split("OK ", 1)[1].split(" fingerprint")[0])


@pytest.fixture(scope="module")
def shipped():
    code, out = tool("check_data")
    assert code == 0, out
    return counts(out)


@pytest.fixture
def data(tmp_path):
    d = tmp_path / "data"
    shutil.copytree(GAME / "data", d)
    return d


def edit(path, fn):
    doc = json.loads(path.read_text())
    fn(doc)
    path.write_text(json.dumps(doc, indent=1))


def retile(data, fn):
    path = data / "maps/slice_region/terrain.txt"
    rows = path.read_text().splitlines()
    fn(rows)
    path.write_text("\n".join(rows) + "\n")


def stream_tile(data):
    rows = (data / "maps/slice_region/terrain.txt").read_text().splitlines()
    for y, row in enumerate(rows):
        if "~" in row:
            return [row.index("~"), y]


def check(data):
    return tool("check_data", "--data", str(data))


def find(lst, id_):
    return next(x for x in lst if x["id"] == id_)


MISTAKES = {
    "misspelt key": (
        lambda d: edit(d / "items/food.json", lambda doc: find(doc["items"], "berries").update(weigth=1)),
        'unknown key "weigth"'),
    "unknown property": (
        lambda d: edit(d / "items/food.json", lambda doc: find(doc["items"], "berries")["properties"].update(tastiness=3)),
        "not a known property"),
    "reference to nothing": (
        lambda d: edit(d / "processes/gathering.json",
                       lambda doc: find(doc["processes"], "draw_water")["outputs"][0].update(item="unicorn")),
        'no items definition "unicorn"'),
    "duplicate id": (
        lambda d: (d / "items/more_berries.json").write_text(json.dumps(
            {"schema": 1, "items": [{"id": "berries", "label": "More berries", "weight": 0.1}]})),
        "already defined in items/food.json"),
    "action outside the vocabulary": (
        lambda d: edit(d / "bonds/people.json",
                       lambda doc: find(doc["bonds"], "friend")["roles"]["friend"]["obligations"][0].update(action="hug")),
        '"hug" is not a known word'),
    "stages out of order": (
        lambda d: edit(d / "needs/physiological.json", lambda doc: find(doc["needs"], "food")["stages"].reverse()),
        "mild to severe"),
    "symmetric bond with two roles": (
        lambda d: edit(d / "bonds/people.json",
                       lambda doc: find(doc["bonds"], "friend")["roles"].update(rival={"label": "Rival"})),
        "symmetric bond has one role"),
    "place given obligations": (
        lambda d: edit(d / "bonds/places.json",
                       lambda doc: find(doc["bonds"], "home")["roles"]["homestead"].update(
                           obligations=[{"action": "pay_wage"}])),
        "a place has no agency"),
    "config section missing": (
        lambda d: edit(d / "config/world.json", lambda doc: doc.pop("clock")),
        'no config file sets "clock"'),
    "gated skill without teaching hours": (
        lambda d: edit(d / "skills/starter.json", lambda doc: find(doc["skills"], "medicine").pop("teaching_hours_to_unlock")),
        "needs teaching_hours_to_unlock"),
    "station nobody provides": (
        lambda d: edit(d / "processes/cooking.json",
                       lambda doc: find(doc["processes"], "cook_mushroom_stew")["requires"].update(station="oven")),
        'no structure declares the tag "oven"'),
    "broken JSON": (
        lambda d: (d / "items/food.json").write_text('{"schema": 1, "items": [ {"id": "berries", }'),
        "items/food.json: line"),
    "unknown need driver": (
        lambda d: edit(d / "needs/physiological.json", lambda doc: find(doc["needs"], "food")["change"].update(driver="magic")),
        '"driver" should be one of'),
    "value out of range": (
        lambda d: edit(d / "needs/physiological.json",
                       lambda doc: find(doc["needs"], "food")["stages"][1]["effects"].update(capacity=1.5)),
        "should be between 0 and 1"),
    "alias to nothing": (
        lambda d: (d / "aliases.json").write_text(json.dumps({"schema": 1, "aliases": {"items": {"old": "nothing_here"}}})),
        'no items definition "nothing_here"'),
    "map character reused": (
        lambda d: edit(d / "terrain/slice.json", lambda doc: find(doc["terrain"], "rock").update(char=".")),
        'map character "." is already used'),
    "map character nobody defines": (
        lambda d: retile(d, lambda rows: rows.__setitem__(5, "@" + rows[5][1:])),
        '"@" isn\'t any terrain\'s map character'),
    "map row too short": (
        lambda d: retile(d, lambda rows: rows.__setitem__(9, rows[9][:-1])),
        "row 10 is 383 tiles wide"),
    "spawn in the stream": (
        lambda d: edit(d / "maps/slice_region/map.json", lambda doc: doc["map"].update(spawn=stream_tile(d))),
        "should be [x, y] on a walkable tile"),
    "structure off the map": (
        lambda d: edit(d / "maps/slice_region/map.json", lambda doc: doc["map"]["structures"][0].update(pos=[382, 10])),
        "doesn't fit inside the map"),
    "season without daylight hours": (
        lambda d: edit(d / "config/world.json", lambda doc: doc["calendar"]["daylight"].pop("winter")),
        "no sunrise and sunset for winter"),
    "start on a map that doesn't exist": (
        lambda d: edit(d / "config/world.json", lambda doc: doc["start"].update(map="atlantis")),
        'there is no map "atlantis"'),
    "wrong schema version": (
        lambda d: edit(d / "skills/starter.json", lambda doc: doc.update(schema=2)),
        '"schema" should be 1'),
}


@pytest.mark.parametrize("name", MISTAKES)
def test_mistakes_are_caught(data, name):
    mutate, expect = MISTAKES[name]
    mutate(data)
    code, out = check(data)
    assert code == 1, out
    assert expect in out, out


def test_new_food_is_data_only(data, shipped):
    # (1.1: hazelnuts are real now, hf_nuts; the example food is beechnuts)
    (data / "items/nuts.json").write_text(json.dumps({"schema": 1, "items": [
        {"id": "beechnuts", "label": "Beechnuts", "tags": ["food", "raw"], "weight": 0.05, "stack": 100,
         "properties": {"nutrition": 2.5}, "spoilage": {"fresh_for_hours": 2160}}]}))
    edit(data / "processes/gathering.json", lambda doc: doc["processes"].append(
        {"id": "gather_beechnuts", "label": "Gather beechnuts", "kind": "gather", "skill": "foraging",
         "labour_minutes": 60, "requires": {"terrain_tag": "forest", "season": ["autumn"]},
         "inputs": [], "outputs": [{"item": "beechnuts", "qty": 5}]}))
    code, out = check(data)
    assert code == 0, out
    assert counts(out)["items"] == shipped["items"] + 1 and counts(out)["processes"] == shipped["processes"] + 1


def test_new_bond_type_is_data_only(data, shipped):
    (data / "bonds/mentor.json").write_text(json.dumps({"schema": 1, "bonds": [
        {"id": "mentor", "label": "Mentor", "symmetric": False, "between": ["person", "person"],
         "roles": {"mentor": {"label": "Mentor", "obligations": [{"action": "teach_skill"}]},
                   "apprentice": {"label": "Apprentice", "obligations": [{"action": "help_with_task"}]}}}]}))
    code, out = check(data)
    assert code == 0, out
    assert counts(out)["bonds"] == shipped["bonds"] + 1
