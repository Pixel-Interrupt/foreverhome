"""1.3 (report_reasons, report_parity): the world report's reasons and parity
(game/tools/check_report131.gd): the AI's notes of each choice's reason leave the world byte for byte
as it was, every choice has a reason kind, a met need or want, a goal that gets nowhere, and three of
a household on one chore are named, a far village's day is summed by the want served, parity lists
what no villager did (the allow-list takes the player's own out), and a release build notes nothing.
The renderer's new rules are also held here without the engine."""
import json
import sys

from conftest import ROOT, tool

sys.path.insert(0, str(ROOT / "scripts"))
import world_report  # noqa: E402

EXPECT = json.loads((ROOT / "scripts" / "expectations.json").read_text())


def test_report131():
    code, out = tool("check_report131", timeout=1200)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out


def _doc(lines, **kw):
    doc = {"source": "test", "day": 40, "year_days": 60, "villages": {"a": {"label": "Ash"}, "b": {"label": "Birch"}},
           "lines": lines, "chains": {}, "invariants": {"count": 0, "first": []}}
    doc.update(kw)
    return doc


def _line(p, d, **kw):
    l = {"v": 1, "w": 1, "d": d, "s": 1, "p": p, "n": 4, "fd": 10.0, "fu": 5.0, "st": {"firewood": 10}, "bl": 5, "sv": 0}
    l.update(kw)
    return l


def test_the_new_lines_have_verdicts():
    _, v = world_report.verdicts(_doc([]), EXPECT)
    for k in ["reasons", "progress", "shared", "parity", "links", "seeking"]:
        assert v[k]["verdict"] in ("GREEN", "AMBER", "RED") and v[k]["why"], v[k]
    assert v["reasons"]["verdict"] == "AMBER"   # too little to judge is never GREEN


def test_goals_with_no_reason_or_a_met_one_are_named():
    good = [_line("a", d, rk={"w": 20, "n": 10, "c": 5}) for d in range(1, 10)]
    _, v = world_report.verdicts(_doc(good), EXPECT)
    assert v["reasons"]["verdict"] == "GREEN", v["reasons"]
    bad = [_line("a", d, rk={"w": 20, "met": 6, "?": 4}, rm={"stock_firewood": 6, "mystery": 4}) for d in range(1, 10)]
    _, v = world_report.verdicts(_doc(bad), EXPECT)
    assert v["reasons"]["verdict"] == "RED" and "stock_firewood" in v["reasons"]["why"], v["reasons"]


def test_stuck_goals_named_and_the_allowed_left_out():
    lines = [_line("a", d, rk={"w": 30}, gs={"sleep": 8, "idle": 5}) for d in range(1, 10)]
    _, v = world_report.verdicts(_doc(lines), EXPECT)
    assert v["progress"]["verdict"] == "GREEN", v["progress"]
    lines = [_line("a", d, rk={"w": 30}, gs={"tend_fire": 4}) for d in range(1, 10)]
    _, v = world_report.verdicts(_doc(lines), EXPECT)
    assert v["progress"]["verdict"] == "RED" and "tend_fire" in v["progress"]["why"], v["progress"]


def test_piled_on_chores_named_and_the_allowed_left_out():
    lines = [_line("a", d, rk={"w": 30}, wp={"sleep": 8, "satisfy": 2}) for d in range(1, 10)]
    _, v = world_report.verdicts(_doc(lines), EXPECT)
    assert v["shared"]["verdict"] == "GREEN", v["shared"]
    lines = [_line("a", d, rk={"w": 30}, wp={"tend_fire": 7}) for d in range(1, 10)]
    _, v = world_report.verdicts(_doc(lines), EXPECT)
    assert v["shared"]["verdict"] == "RED" and "tend_fire" in v["shared"]["why"], v["shared"]


def test_parity_few_is_amber_many_red_and_the_allowed_green():
    par = {"universe": {"make": 10, "cast": 3}, "villagers": {}, "missing": {"make": ["a", "b"], "cast": ["x"]},
           "pc_only": ["x"], "labels": {}}
    _, v = world_report.verdicts(_doc([], parity=par), EXPECT)
    assert v["parity"]["verdict"] == "AMBER" and "x" in v["parity"]["why"], v["parity"]
    many = dict(par, missing={"make": list("abcdefgh")})
    _, v = world_report.verdicts(_doc([], parity=many), EXPECT)
    assert v["parity"]["verdict"] == "RED", v["parity"]
    exp = json.loads(json.dumps(EXPECT))
    exp["parity"]["allow"] = {"a": "t", "b": "t", "x": "t"}
    _, v = world_report.verdicts(_doc([], parity=par), exp)
    assert v["parity"]["verdict"] == "GREEN", v["parity"]


def test_every_allowed_exception_says_why():
    for k in ["progress", "shared", "parity"]:
        for goal, why in EXPECT[k]["allow"].items():
            assert isinstance(why, str) and len(why) > 5, (k, goal)


def test_the_markdown_lists_far_days_and_parity(tmp_path):
    import subprocess
    par = {"universe": {"make": 10}, "villagers": {}, "missing": {"make": ["bake_rye_bread"]}, "pc_only": [], "labels": {"bake_rye_bread": "Bake rye bread"}}
    lines = [_line("a", d, fw={"food": 10.0, "fuel": 2.0}) for d in range(1, 5)]
    p = tmp_path / "r.json"
    p.write_text(json.dumps(_doc(lines, parity=par)))
    out = subprocess.run([sys.executable, str(ROOT / "scripts" / "world_report.py"), str(p)], capture_output=True, text=True, check=True).stdout
    assert "### Far villages' days" in out and "food 83%" in out
    assert "### Never done by a villager" in out and "Bake rye bread" in out


def test_only_never_done_counts_and_the_spells_are_one_line():
    par = {"universe": {"make": 10, "cast": 20}, "villagers": {}, "pc_only": [], "labels": {},
           "missing": {"make": ["a", "b", "c", "d", "e", "f", "g"], "cast": ["s%d" % i for i in range(20)]},
           "never": {"make": ["a"]}, "no_chance": {"make": {k: "no villager had rye" for k in "bcdefg"}},
           "spells": {"never": 20, "of": 20, "known": []}}
    _, v = world_report.verdicts(_doc([], parity=par), EXPECT)
    assert v["parity"]["verdict"] == "AMBER" and "6 more no villager had the chance at" in v["parity"]["why"], v["parity"]
    assert "the day step casts nothing" in v["parity"]["why"] and "s3" not in v["parity"]["why"], v["parity"]
    known = dict(par, spells={"never": 20, "of": 20, "known": ["s1"]}, never={"make": []})
    _, v = world_report.verdicts(_doc([], parity=known), EXPECT)
    assert v["parity"]["verdict"] == "AMBER", v["parity"]   # the one spell line counts once villagers knew one
    none = dict(par, never={"make": []})
    _, v = world_report.verdicts(_doc([], parity=none), EXPECT)
    assert v["parity"]["verdict"] == "GREEN", v["parity"]


def test_the_markdown_says_which_list_and_why(tmp_path):
    import subprocess
    par = {"universe": {"make": 10, "cast": 2}, "villagers": {}, "pc_only": [], "labels": {"a": "Bake bread", "b": "Brew ale"},
           "missing": {"make": ["a", "b"], "cast": ["x", "y"]}, "never": {"make": ["a"]},
           "no_chance": {"make": {"b": "no villager had barley"}}, "spells": {"never": 2, "of": 2, "known": ["x"]}}
    p = tmp_path / "r.json"
    p.write_text(json.dumps(_doc([], parity=par)))
    out = subprocess.run([sys.executable, str(ROOT / "scripts" / "world_report.py"), str(p)], capture_output=True, text=True, check=True).stdout
    never = out.index("### Never done by a villager")
    lacked = out.index("### Never had the chance")
    assert never < out.index("Bake bread") < lacked < out.index("Brew ale: no villager had barley")
    assert "the day step casts nothing (villagers knew x)" in out[never:lacked]


def _fed_by():
    """Every source of a need and kind of life goal in the game's data, as the report's facts hold them."""
    needs, kinds = {}, {}
    for p in (ROOT / "game" / "data" / "needs").glob("*.json"):
        for n in json.loads(p.read_text())["needs"]:
            needs.update({"%s.%s" % (n["id"], k): -1 for k in n["change"]})
    for p in (ROOT / "game" / "data" / "goals").glob("*.json"):
        kinds.update({g["kind"]: 0 for g in json.loads(p.read_text())["goals"]})
    return {"sources": needs, "goals": kinds, "people": 0}


def test_every_source_of_a_need_says_who_seeks_it():
    """report_links: a new source or life goal is not added without saying who seeks it."""
    unnamed, _ = world_report._links_split(_doc([], links=_fed_by()), EXPECT["links"])
    assert unnamed == []
    ledger = ROOT / "docs" / "ASKS.md"   # (private: the public repo's tests run without it)
    asks = ledger.read_text() if ledger.exists() else None
    data = _fed_by()
    for part in ["sources", "goals"]:
        for k, x in EXPECT["links"][part].items():
            assert k in data[part], "%s is no longer in the data" % k
            assert x["how"] in ("sought", "given", "partly", "missing") and len(x["by"]) > 5, k
            assert asks is None or "ask" not in x or "| %s |" % x["ask"] in asks, (k, x["ask"])


def test_links_unnamed_is_red_unsought_amber_and_all_sought_green(tmp_path):
    facts = {"sources": {"comfort.bed": 1, "comfort.base": -1, "comfort.hanging": 7}, "goals": {}, "people": 9}
    e = {"title": "t", "amber_most": 0, "name_most": 3, "tuning": ["base"], "goals": {},
         "sources": {"comfort.bed": {"how": "sought", "by": "beds"}, "comfort.hanging": {"how": "missing", "by": "nobody asks"}}}
    v, why = world_report.links(world_report.Facts(_doc([], links=facts)), e)
    assert v == "AMBER" and "comfort.hanging" in why, why
    assert any("7 of 9 without" in l for l in world_report.links_list(_doc([], links=facts), {"links": e}))
    fine = dict(e, sources=dict(e["sources"], **{"comfort.hanging": {"how": "sought", "by": "asked for"}}))
    assert world_report.links(world_report.Facts(_doc([], links=facts)), fine)[0] == "GREEN"
    new = dict(facts, sources=dict(facts["sources"], **{"comfort.music": 9}))
    v, why = world_report.links(world_report.Facts(_doc([], links=new)), e)
    assert v == "RED" and "comfort.music" in why, why


def _sought(**went):
    by = {k.replace("__", "."): {"short": n, "went": w, "had": w // 2, "had_idle": 1, "how": {"company": w} if w else {}} for k, (n, w) in went.items()}
    return _doc([], seeking={"days": 3, "by": by})


def test_seeking_red_when_the_short_never_go_after_it():
    """links_happen: said to be sought, and nobody who went short did anything about it."""
    v = lambda d: world_report.verdicts(d, EXPECT)[1]["seeking"]
    assert v(_doc([]))["verdict"] == "AMBER"   # (no days lived: nothing to say)
    assert v(_sought(belonging__per_chat=(5, 0)))["verdict"] == "AMBER"   # (too few short)
    bad = v(_sought(belonging__per_chat=(40, 0), safety__fire=(40, 30)))
    assert bad["verdict"] == "RED" and "belonging.per_chat" in bad["why"] and "safety.fire" not in bad["why"], bad
    good = _sought(belonging__per_chat=(40, 10), safety__fire=(40, 30))
    assert v(good)["verdict"] == "GREEN" and "25%" in v(good)["why"], v(good)
    assert any("| belonging.per_chat | 40 | 25% |" in l for l in world_report.seeking_list(good))


def test_every_sought_source_says_what_going_after_it_looks_like():
    sk = EXPECT["seeking"]
    goals = (ROOT / "game" / "sim").rglob("*.gd")
    code = "\n".join(p.read_text() for p in goals)
    for k, x in EXPECT["links"]["sources"].items():
        if x["how"] == "sought":
            assert k in sk["acts"] or k in sk["uncounted"], "%s: say in `seeking` what someone short of it does" % k
    for k, acts in sk["acts"].items():
        assert k in EXPECT["links"]["sources"] and acts, k
        for a in acts:
            assert a.startswith("r:") or '"%s"' % a.removeprefix("e:") in code, (k, a)
