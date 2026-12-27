"""0.79 (costs079): what each feature costs (game/tools/feature_costs079.gd, scripts/perf_by_feature.py).

The tool runs a short stretch of a fresh world, prints the feature table with nothing left
unassigned, and takes one feature away (the ablation) without error; the phone-log reader turns
a log of both formats (before and after 0.79's labels) into the same table. The measurement itself
is on the designer's world (docs/COSTS.md); these only hold that the tools run."""
import subprocess
import sys

from conftest import ROOT, tool

LOG = """\
01-01 00:00:00.586 1 2 I godot   : PERF sec: 41 frames (37 ran time, 54 ticks), 18 over 14 ms (worst 83), 37 missed a refresh (worst delta 83); mean ms sim 7.1, map 4.4, hud 1.0, save 1.3, rest 2.4; sim parts: think 64.3, needs 35.8, step loop 23.8, act walk 18.0, animals 13.1, ai 10.9, tiers.update 7.6, think Ilse, a pilgrim 408 7.0
01-01 00:00:01.610 1 2 I godot   : PERF sec: 48 frames (48 ran time, 62 ticks), 14 over 14 ms (worst 17), 47 missed a refresh (worst delta 24); mean ms sim 7.1, map 4.0, hud 0.9, save 0.0, rest 0.7; sim parts: needs 62.0, think farm 61.0, step loop 43.8, act walk 25.1, animals wild 22.9, ai gate 18.8, breaks, sleep 10.2, hour news 9.6
01-01 00:00:01.611 1 2 I godot   : PERF view: 48 frames; parts: map people 80.1, fx draw 20.0, fx draw:life 5.0, map labels 30.0, labels place 10.0, hud needs 9.0, choose needs 3.0
"""


def test_costs079_tool_runs():
    code, out = tool("feature_costs079", "--world", "fresh", "--seconds", "2", "--warm", "1", "--rounds", "1",
                     "--ablate", "news", timeout=900)
    assert code == 0, out
    assert "The simulation, wait:" in out, out
    assert "People's needs" in out and "Walking and paths" in out, out
    assert "labels no rule knows" not in out, out
    assert "Ablation (wait)" in out and "news" in out, out


def test_perf_by_feature_reads_both_formats(tmp_path):
    log = tmp_path / "perf.txt"
    log.write_text(LOG)
    p = subprocess.run([sys.executable, str(ROOT / "scripts" / "perf_by_feature.py"), "--subs", str(log)],
                       capture_output=True, text=True, timeout=60)
    out = p.stdout + p.stderr
    assert p.returncode == 0, out
    assert "2 seconds of PERF lines" in out, out
    assert "Villagers deciding what to do" in out and "farming" in out, out
    assert "Map: people and animals" in out and "Map: names over people" in out, out
    assert "life (butterflies, crows, flocks)" in out, out
    assert "labels no rule knows" not in out, out
