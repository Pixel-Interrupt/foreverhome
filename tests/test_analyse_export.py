"""scripts/analyse_export.py reads a real export produced by the headless simulation, and
a synthetic one with known events for the per-person and per-day numbers (M6)."""
import csv
import json
import subprocess
import sys

from conftest import ROOT, tool

SCRIPT = ROOT / "scripts" / "analyse_export.py"
DAY = 86400
HOUR = 3600


def make_export(tmp_path):
    out = tmp_path / "export.json"
    code, log = tool("sim_run", "--dir", str(tmp_path / "w"), "--seed", "3", "--hours", "50", "--export", str(out))
    assert code == 0, log
    return out


def run(*args):
    return subprocess.run([sys.executable, str(SCRIPT), *map(str, args)], capture_output=True, text=True)


def synthetic(tmp_path):
    """A hand-made world: Wren (2) and Hale (3) at the homestead (1); Hale dies of thirst at
    the start of day 2; the world is 6 h into day 3."""
    def ev(t, kind_, who, **data):  # kind_: event data may itself carry a "kind" (kept_word)
        return {"t": t, "kind": kind_, "who": who, "data": data}

    now = 2 * DAY + 6 * HOUR
    t1 = 6 * HOUR + 10 * HOUR
    events = [
        ev(6 * HOUR, "founded", [2, 1], name="the homestead"),
        ev(30000, "need_stage", [3], need="water", stage="thirsty", worse=True),
        ev(t1, "need_stage", [2], need="food", stage="hungry", worse=True),
        ev(t1 + 5 * HOUR, "need_stage", [2], need="food", stage="weak", worse=True),
        ev(t1 + 8 * HOUR, "need_met", [2], need="food"),
        ev(DAY, "died", [3], cause="water", stage="dehydrating"),
        ev(DAY + 2 * HOUR, "break_started", [2], why="cold and hungry", need="warmth", hours=4),
        ev(DAY + 6 * HOUR, "break_ended", [2], hours=4.0),
        ev(DAY + 7 * HOUR, "obligation_broken", [2, 3], type="employer", action="pay_wage"),
        ev(DAY + 8 * HOUR, "kept_word", [2, 3], kind="help"),
        ev(DAY + 9 * HOUR, "kept_word", [2, 3], kind="help"),
        ev(DAY + 10 * HOUR, "fire_out", [9], type="campfire"),
        ev(DAY + 11 * HOUR, "rotted", [2], item="berries", qty=3),
        ev(DAY + 12 * HOUR, "rotted", [9], item="roots", qty=2),
        ev(DAY + 20 * HOUR, "break_started", [2], why="lonely", need="belonging", hours=4),  # never ends
        ev(2 * DAY + 1 * HOUR, "made", [2], process="forage_berries", made={"berries": 5}),
        ev(2 * DAY + 2 * HOUR, "made", [2], process="forage_berries", made={"berries": 3}),
        ev(2 * DAY + 3 * HOUR, "made", [2], process="chop_firewood", made={"firewood": 2}),
        ev(2 * DAY + 4 * HOUR, "fire_out", [9], type="campfire"),
    ]

    def person(id_, name, alive=True, died=0):
        return {"id": id_, "kind": "person", "name": name, "persistent": True, "born": -17 * 60 * DAY, "pos": [1, 1],
                "needs": {"food": 90.0, "water": 80.0}, "skills": {}, "attributes": {}, "modifiers": [], "inventory": [],
                "action": None, "health": 100.0, "alive": alive, "died": died, "cause": "" if alive else "water"}

    doc = {
        "format": "foreverhome-world", "format_version": 5, "game_version": "0.5.0", "save_seq": 7,
        "clock": {"game_seconds": now}, "next_id": 10, "pc": 2, "homestead": 1, "map": {"id": "slice_region"},
        "structures": [{"id": 9, "type": "campfire", "pos": [0, 0], "fuel": 0.0}], "plans": [], "depleted": [],
        "entities": [{"id": 1, "kind": "place", "name": "the homestead", "persistent": True, "born": 0, "pos": None,
                      "needs": {}, "skills": {}, "attributes": {}, "modifiers": [], "inventory": [], "action": None,
                      "health": 100.0, "alive": True, "died": 0, "cause": ""},
                     person(2, "Wren"), person(3, "Hale", alive=False, died=DAY)],
        "opinions": [], "bonds": [{"id": 4, "type": "home", "a": 2, "b": 1, "since": 0, "state": {}}],
        "events": events, "homestead_history": [events[0], events[5]],
        "obituaries": [{"id": 3, "name": "Hale", "born": -17 * 60 * DAY, "died": DAY, "cause": "water", "stage": "dehydrating"}],
        "definitions": {"config": {"calendar": {"season_days": 15, "seasons": ["spring", "summer", "autumn", "winter"]}}},
    }
    path = tmp_path / "synthetic.json"
    path.write_text(json.dumps(doc))
    return path


def test_summary_text(tmp_path):
    p = run(make_export(tmp_path))
    assert p.returncode == 0, p.stderr
    assert "Wren (PC)" in p.stdout and "1 joined" in p.stdout and "spring day 3" in p.stdout   # (0.97: a world begins by joining a village)
    assert "stage hours:" in p.stdout and "Fires gone out:" in p.stdout


def test_summary_json(tmp_path):
    p = run(make_export(tmp_path), "--json")
    s = json.loads(p.stdout)
    assert s["has_definitions"] and 60 < s["people"][0]["needs"]["food"] < 100.0  # 50 h in, getting hungry
    # Wren, the map's eight people (the hermit since slice 4, Eastmere's three since slice 7), Bree working for Orrin, Aldith's son
    # (0.31: villagers befriend each other too, so a friendship or two more may have formed in 50 h.)
    assert s["bonds"]["home"] == 9 and s["bonds"]["employer"] == 1 and s["bonds"]["parent"] == 1 and 4 <= s["bonds"]["friend"] <= 7, s["bonds"]
    wren = s["people"][0]
    assert wren["is_pc"] and sum(wren["stage_hours"].values()) > 0  # hungry/tired at some point in 50 h
    assert len(s["days"]) == 3 and 9 <= s["days"][0]["alive"] <= 10, s["days"][0]  # (a passer-by may be about)


def test_rejects_other_files(tmp_path):
    f = tmp_path / "x.json"
    f.write_text('{"hello": 1}')
    p = run(f)
    assert p.returncode == 2 and "not a Foreverhome world" in p.stderr


def test_per_person_stats(tmp_path):
    p = run(synthetic(tmp_path), "--json")
    assert p.returncode == 0, p.stderr
    s = json.loads(p.stdout)
    wren, hale = s["people"]
    # Stage hours from the stage/met events: hungry 5 h then weak 3 h, then met.
    assert wren["stage_hours"] == {"food:hungry": 5.0, "food:weak": 3.0}
    # Hale's thirst was never seen to: it runs until his death at the start of day 2.
    assert hale["stage_hours"] == {"water:thirsty": round((DAY - 30000) / HOUR, 2)}
    # Two breaks: one of 4 h, one still going at the end of the world (10 h).
    assert wren["breaks"] == 2 and wren["break_hours"] == 14.0
    assert wren["kept_word"] == 2 and wren["obligations_broken"] == 1
    assert hale["kept_word"] == 0 and hale["obligations_broken"] == 0 and hale["breaks"] == 0
    assert wren["made"] == {"chop_firewood": {"firewood": 2}, "forage_berries": {"berries": 8}}
    assert wren["rotted"] == {"berries": 3}
    assert s["fires_out"] == 2 and s["rotted"] == {"berries": 3, "roots": 2}
    assert s["deaths"] == [{"who": "Hale", "cause": "water", "when": "Year 1, spring day 2, 00:00"}]


def test_per_person_text(tmp_path):
    p = run(synthetic(tmp_path))
    assert p.returncode == 0, p.stderr
    assert "food:hungry 5, food:weak 3" in p.stdout
    assert "breaks: 2 (14 h); word kept 2, broken 1" in p.stdout
    assert "made: chop_firewood: 2 firewood; forage_berries: 8 berries" in p.stdout
    assert "Fires gone out: 2; rotted: 3 berries, 2 roots" in p.stdout
    assert "Hale DEAD" in p.stdout


def test_csv_per_day(tmp_path):
    out = tmp_path / "days.csv"
    p = run(synthetic(tmp_path), "--csv", out)
    assert p.returncode == 0, p.stderr
    assert "Wren (PC)" in p.stdout  # the summary is still printed
    with open(out, newline="") as f:
        rows = list(csv.DictReader(f))
    assert [r["day"] for r in rows] == ["1", "2", "3"]
    assert [r["alive"] for r in rows] == ["2", "1", "1"]
    assert [r["deaths"] for r in rows] == ["0", "1", "0"]
    assert [r["stage_entries"] for r in rows] == ["3", "0", "0"]
    assert [r["breaks"] for r in rows] == ["0", "2", "0"]
    assert [r["items_made"] for r in rows] == ["0", "0", "10"]


def test_csv_in_json_summary(tmp_path):
    s = json.loads(run(synthetic(tmp_path), "--json").stdout)
    assert s["days"][1] == {"day": 2, "alive": 1, "deaths": 1, "stage_entries": 0, "breaks": 2, "items_made": 0}
