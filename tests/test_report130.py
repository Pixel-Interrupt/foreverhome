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
    long = [_line("a", d, sv=20) for d in range(1, 70)]
    _, v = world_report.verdicts(_doc(long), EXPECT)
    assert v["strain"]["verdict"] == "RED", v["strain"]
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
