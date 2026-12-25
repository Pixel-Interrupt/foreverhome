"""0.67.1: the Arena playtest's fixes (game/tools/check_arena0671.gd): every opponent kind matched
to the side brought (alone, three, the whole household; a sounder of boars against a village,
never one), a match that starts at once on every ground against every opponent, each person's
blows, kills, foes, spells, healing and warding counted, a match's record whole and one line of
the log (which rotates past its size), and a boar that takes several good blows. Again on the
player's world (world16, `FH_PLAYTEST_WORLD16`, else build/logs/phone/world16.json above the
checkout) when it is here. Also scripts/arena_report.py on a made log."""
import json
import os
import subprocess
import sys
from pathlib import Path

from conftest import GAME, ROOT, tool


def _world16():
    env = os.environ.get("FH_PLAYTEST_WORLD16")
    if env:
        return env
    for base in [ROOT, *ROOT.parents[:3]]:
        p = Path(base) / "build" / "logs" / "phone" / "world16.json"
        if p.exists():
            return str(p)
    return ""


def test_arena0671(tmp_path):
    w = _world16()
    args = ["--dir", str(tmp_path)] + (["--playtest", w] if w else [])
    code, out = tool("check_arena0671", *args, timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out


def _match(foe, n_you, winner, secs, events):
    fighters = [{"name": f"Y{i}", "side": "you", "kind": "person"} for i in range(n_you)]
    fighters += [{"name": "W1", "side": "foe", "kind": "wolf"}, {"name": "W2", "side": "foe", "kind": "wolf"}]
    summary = [{"name": "W1", "side": "foe", "fell": True}, {"name": "Y0", "side": "you", "fell": False, "broke": True}]
    return {"match": 1, "foe": foe, "ground": "field", "fighters": fighters, "events": events,
            "outcome": {"winner": winner, "seconds": secs}, "matching": {"ratio": 0.9}, "summary": summary}


def test_arena_report_reads_a_log(tmp_path):
    ev = [{"t": 10, "kind": "attacked", "who": ["Y0", "W1"], "data": {"damage": 5, "method": "melee", "item": "spear", "critical": True}},
          {"t": 20, "kind": "attacked", "who": ["W1", "Y0"], "data": {"damage": 0, "method": "melee"}},
          {"t": 30, "kind": "attacked", "who": ["Y0", "W2"], "data": {"damage": 0, "method": "ranged", "item": "bow", "missed": True}},
          {"t": 31, "kind": "morale_broke", "who": ["Y0"], "data": {}},
          {"t": 32, "kind": "morale_held", "who": ["W2"], "data": {}}]
    log = tmp_path / "matches.jsonl"
    log.write_text("\n".join(json.dumps(m) for m in [_match("wolves", 1, "you", 90, ev), _match("wolves", 1, "foe", 150, ev),
                                                        _match("boar", 3, "", 60, [])]) + "\nnot json\n")
    p = subprocess.run([sys.executable, str(ROOT / "scripts" / "arena_report.py"), str(log)], capture_output=True, text=True)
    assert p.returncode == 0, p.stderr
    out = p.stdout
    assert "3 matches" in out
    assert "wolves" in out and "50%" in out and "2:00" in out   # two wolf matches: one won, one lost, 2 min on average
    assert "spear" in out and "wolf bite" in out and "bow" in out
    assert "nerve checks: 4, broke 50%" in out
    assert "W1 (theirs) x3" in out and "Y0 (yours) x3" in out   # (the boar match has the same card)
    j = subprocess.run([sys.executable, str(ROOT / "scripts" / "arena_report.py"), str(log), "--json"], capture_output=True, text=True)
    data = json.loads(j.stdout)
    assert data["matchups"]["wolves|1"]["won"] == 1 and data["weapons"]["spear"]["crits"] == 2


def test_the_arena_writes_its_log_and_nothing_else():
    """The log is the Arena's one write: ArenaLog appends a line, rotating past MOST; the view writes
    it once a match (finish, or a match left), with the logcat line; Store still refuses an Arena's
    world."""
    view = (GAME / "view" / "arena_view.gd").read_text()
    assert "ArenaLog.append(rec, log_dir)" in view and 'print("ARENA match %d:' in view
    log = (GAME / "sim" / "save" / "arena_log.gd").read_text()
    assert 'const FILE := "matches.jsonl"' in log and 'const PREV := "matches.prev.jsonl"' in log and "5 * 1024 * 1024" in log
    store = (GAME / "sim" / "save" / "store.gd").read_text()
    assert "static func is_arena(w) -> bool:" in store


def test_no_let_it_run_left():
    for f in ["view/arena_view.gd", "sim/systems/arena.gd", "view/main.gd", "view/help.gd"]:
        src = "\n".join(line.split("#")[0] for line in (GAME / f).read_text().splitlines())   # (the code, not the comments)
        assert "autopilot" not in src and "let_run" not in src and "Let it run" not in src, f
