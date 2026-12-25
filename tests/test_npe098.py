"""0.98 (npe_switch): "Try as a new player" on the files (game/tools/check_npe098.gd,
sim/save/trial.gd): the real world's folder goes aside whole and comes back byte for byte, a trial
goes to trials/<n>/ with its logs, a trial from a trial never touches the kept world, never two
worlds aside, the trials capped, a switch killed half-way finished on the next start, a failed move
changes nothing; and the wiring (Ties and cost, the boot's recovery, the menu, the title)."""
from conftest import ROOT, tool


def test_npe098():
    code, out = tool("check_npe098", timeout=600)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 8, out


def test_the_switch_is_wired():
    trial = (ROOT / "game/sim/save/trial.gd").read_text()
    assert "Ties and cost:" in trial
    main = (ROOT / "game/view/main.gd").read_text()
    assert "Trial.recover(wdir)" in main, "a switch killed half-way is finished before the world is opened"
    assert "Ties and cost:" in main.split("# --- 0.98 (npe_switch)")[1][:3000]
    menu = (ROOT / "game/view/menu_panel.gd").read_text()
    assert '"Try as a new player"' in menu and '"Back to my world"' in menu
    title = (ROOT / "game/view/title_screen.gd").read_text()
    assert "Trial.active(" in title
