"""1.3 (world_report): the world report and the debug day log (game/tools/check_report130.gd). The
report reads a fixture save and a short fresh world and gives every expectation a verdict; a village
with its stores emptied and its people hungry goes RED; the day log writes only when enabled (the
screen enables it in a debug build only), rotates, and keeps its lines small; the day's turn is
cheap on the designer's world (`FH_PLAYTEST_WORLD`, else the newest pull under build/logs/phone above
the checkout; read only). The renderer's rules are also held here without the engine."""
import json
import os
import subprocess
import sys
from pathlib import Path

from conftest import ROOT, tool

sys.path.insert(0, str(ROOT / "scripts"))
import world_report  # noqa: E402

EXPECT = json.loads((ROOT / "scripts" / "expectations.json").read_text())


def _world():
    env = os.environ.get("FH_PLAYTEST_WORLD")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        pulls = sorted((Path(base) / "build" / "logs" / "phone").glob("pull-*/world.json"))
        if pulls:
            return str(pulls[-1])
    return ""


def test_report130():
    w = _world()
    code, out = tool("check_report130", *(["--playtest", w] if w else []), timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 5, out


def _doc(lines, **kw):
    doc = {"source": "test", "day": 40, "year_days": 60, "villages": {"a": {"label": "Ash"}, "b": {"label": "Birch"}},
           "lines": lines, "chains": {}, "invariants": {"count": 0, "first": []}}
    doc.update(kw)
    return doc


def _line(p, d, **kw):
    l = {"v": 1, "w": 1, "d": d, "s": 1, "p": p, "n": 4, "fd": 10.0, "fu": 5.0, "st": {"firewood": 10}, "bl": 5, "sv": 0}
    l.update(kw)
    return l


def test_every_expectation_has_a_verdict():
    _, v = world_report.verdicts(_doc([]), EXPECT)
    assert set(v) == set(world_report.ORDER)
    assert all(x["verdict"] in ("GREEN", "AMBER", "RED") and x["why"] for x in v.values())


def test_hunger_beside_a_full_store_is_red():
    lines = [_line("a", d) for d in range(1, 30)] + [_line("b", d) for d in range(1, 30)]
    lines[5]["di"] = {"food": 1}   # died of hunger with ten days of food a head at home
    _, v = world_report.verdicts(_doc(lines), EXPECT)
    assert v["subsist"]["verdict"] == "RED", v["subsist"]


def test_a_village_short_most_days_is_red_and_named():
    lines = [_line("a", d) for d in range(1, 30)] + [_line("b", d, fd=0.5) for d in range(1, 30)]
    _, v = world_report.verdicts(_doc(lines), EXPECT)
    assert v["subsist"]["verdict"] == "RED" and "Birch" in v["subsist"]["why"], v["subsist"]


def test_a_year_strained_is_red_and_healing_green():
    def of(**kw):
        return world_report.verdicts(_doc([_line("a", d, **kw) for d in range(1, 70)]), EXPECT)[1]["strain"]
    assert of(sv=20, sk=14, sp=0)["verdict"] == "RED"
    old = of(sv=20, sk=14)
    assert old["verdict"] == "AMBER" and "before 1.7" in old["why"], old
    assert of(sv=20, sk=14, sp=13)["verdict"] == "GREEN"   # its pits hold it there
    assert of(sv=60, sk=25, sp=24)["verdict"] == "RED"     # dug past where it should have eased off
    c = json.loads((ROOT / "game" / "data" / "config" / "balance.json").read_text())["balance"]
    assert EXPECT["strain"]["held_red"] == int(c["felt_from"] + c["restless_from"] * (c["full_at"] - c["felt_from"]))
    short = [_line("a", d, sv=20 if d < 5 else 0) for d in range(1, 70)]
    _, v = world_report.verdicts(_doc(short), EXPECT)
    assert v["strain"]["verdict"] == "GREEN", v["strain"]


def test_raids_of_plenty_are_red_and_of_hunger_green():
    full = [_line("a", d, ra=1 if d % 5 == 0 else 0) for d in range(1, 30)]
    _, v = world_report.verdicts(_doc(full), EXPECT)
    assert v["raids"]["verdict"] == "RED", v["raids"]
    lean = [_line("a", d, fd=1.0, ra=1 if d % 5 == 0 else 0) for d in range(1, 30)]
    _, v = world_report.verdicts(_doc(lean), EXPECT)
    assert v["raids"]["verdict"] == "GREEN", v["raids"]


def test_a_world_with_nobody_raiding_has_no_teeth():
    def v(days, *more):
        return world_report.verdicts(_doc([_line("a", d) for d in range(1, days)] + list(more)), EXPECT)[1]["teeth"]
    assert v(70)["verdict"] == "RED"
    assert v(30)["verdict"] == "AMBER" and "too short" in v(30)["why"]
    hunger = _line("a", 3, ra=1)
    assert v(70, hunger)["verdict"] == "AMBER" and "none for greed" in v(70, hunger)["why"]
    road = {"v": 1, "d": 4, "s": 1, "p": "bands", "wl": 1}
    assert v(70, road)["verdict"] == "AMBER" and "none for hunger" in v(70, road)["why"]
    assert v(70, hunger, road)["verdict"] == "GREEN"
    hungry_band = {"v": 1, "d": 4, "s": 1, "p": "bands", "ra": 3, "rg": 1, "rj": 1}
    got = v(70, hungry_band)
    assert got["verdict"] == "GREEN" and "1 raids for hunger, 1 for greed" in got["why"] and "1 for a grudge" in got["why"], got


def test_need_answered_by_its_goals():
    gn = {"food": {"satisfy": 20, "gather_food": 10, "idle": 2}, "rest": {"sleep": 10, "break:sleep": 2}}
    _, v = world_report.verdicts(_doc([_line("a", 1, gn=gn)]), EXPECT)
    assert v["need"]["verdict"] == "GREEN", v["need"]
    gn = {"food": {"idle": 30, "chat": 10}}
    _, v = world_report.verdicts(_doc([_line("a", 1, gn=gn)]), EXPECT)
    assert v["need"]["verdict"] == "RED", v["need"]


def test_trade_passed_along_is_green():
    chains = {"deals": 12, "units": 200, "passed": 30, "max_hops": 3, "dist_mean": 120, "dist_max": 250}
    _, v = world_report.verdicts(_doc([_line("a", d) for d in range(1, 30)], chains=chains), EXPECT)
    assert v["trade"]["verdict"] == "GREEN", v["trade"]
    _, v = world_report.verdicts(_doc([_line("a", d) for d in range(1, 30)], chains={"deals": 0}), EXPECT)
    assert v["trade"]["verdict"] == "RED", v["trade"]


def test_empty_markets_are_red_and_met_ones_green():
    def v(met, days):
        ms = {"a": {"days": days, "met": met, "near": 2}, "b": {"days": 0, "met": 0, "near": 0}}
        return world_report.verdicts(_doc([], markets=ms), EXPECT)[1]["markets"]
    assert v(0, 10)["verdict"] == "RED"
    assert v(3, 10)["verdict"] == "AMBER"
    assert v(6, 10)["verdict"] == "GREEN"
    assert v(0, 2)["verdict"] == "AMBER"
    assert "Ash 0 of 10" in v(0, 10)["why"]


def test_the_deploy_says_when_a_pull_has_no_day_log():
    s = (ROOT / "scripts" / "deploy.sh").read_text()
    assert "no day log" in s


def test_prints_reach_the_log_file_on_the_release_engine():
    assert "\nrun/flush_stdout_on_print=true\n" in (ROOT / "game" / "project.godot").read_text()


def test_the_markdown_has_a_line_each(tmp_path):
    p = tmp_path / "r.json"
    p.write_text(json.dumps(_doc([_line("a", d) for d in range(1, 30)])))
    out = subprocess.run([sys.executable, str(ROOT / "scripts" / "world_report.py"), str(p)], capture_output=True, text=True, check=True).stdout
    for k in world_report.ORDER:
        assert EXPECT[k]["title"] in out
    assert "### Villages" in out


def test_the_deploy_pulls_the_day_log_without_another_round_trip():
    s = (ROOT / "scripts" / "deploy.sh").read_text()
    assert "days(\\.prev)?\\.jsonl" in s
    runs = [l for l in s.splitlines() if "report_pull" in l and not l.strip().startswith("#")]
    assert not runs, "the report is not on the deploy's critical path: %s" % runs


def test_band_raids_logged_before_they_said_why_are_of_no_known_kind():
    """A 1.6 log counted bands' raids with no word of why; a phone's log goes from that to 1.7's in the middle."""
    def v(bands, **kw):
        lines = [_line("a", d) for d in range(1, 70)] + [{"v": 1, "s": 1, "p": "bands", **b} for b in bands]
        return world_report.verdicts(_doc(lines, **kw), EXPECT)[1]["teeth"]
    old, new = {"d": 4, "ra": 3}, {"d": 9, "ra": 2, "rg": 1}
    got = v([old])
    assert got["verdict"] == "AMBER" and "0 raids for hunger" in got["why"] and "3 by bands with no word of why" in got["why"], got
    got = v([old, new], source="pull")
    assert got["verdict"] == "GREEN" and "1 raids for hunger, 1 for greed" in got["why"] and "3 by bands with no word" in got["why"], got
    got = v([old, new], source="fresh")   # (one build's all through: these three were for hunger)
    assert "4 raids for hunger" in got["why"] and "no word" not in got["why"], got
