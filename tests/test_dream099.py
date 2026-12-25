"""0.99 (npe_three_isles and the designer's 2026-12-22 asks): the three-night tutorial dream
(game/tools/check_dream099.gd; sim/systems/dreaming.gd, sim/systems/vision.gd)."""
from pathlib import Path

from conftest import GAME, tool


def test_dream099():
    code, out = tool("check_dream099", timeout=1500)
    assert "SCRIPT ERROR" not in out, out
    assert out.count("PASS ") >= 11, out
    assert code == 0 and "ALL PASS" in out, out


def test_dream099_wiring():
    ai = (GAME / "sim/systems/ai.gd").read_text()
    assert 'e.ai.has("vision")' in ai   # the one test an ordinary world's think pays
    lazy = (GAME / "sim/core/lazy.gd").read_text()
    assert "vision.gd" not in lazy        # built on demand, never at start-up
    dv = (GAME / "view/dream_view.gd").read_text()
    assert "Dreaming.build(m.defs, real" in dv and "Vision.build(m.defs, real" in dv
    assert "m.appr_ui.open(real" in dv    # the apprenticeship between the nights, on the real world
    for f in Path(GAME / "sim/systems").glob("*.gd"):
        if f.name in ("dreaming.gd", "vision.gd"):
            continue
        assert "Vision.tick" not in f.read_text() or f.name == "ai.gd"
