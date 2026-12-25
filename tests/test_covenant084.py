"""0.84 (covenants): a village's covenant, leaving a village, and challenging its head
(game/tools/check_covenant084.gd).

Each village's head keeps one covenant in keeping with how they see the world (the theme they lean
to most, never named on the screen); breaking it where its people see costs their regard, and one
who keeps breaking it is told to go, then driven out; villagers mostly keep their own. Anyone may
leave their village, and villagers do, rarely, by temper. Anyone grown may challenge their head by
the test the village's ways set: wisdom (a regard contest), skill (the way's craft) or a fight to
the death that nobody else joins."""
from conftest import GAME, tool


def test_covenant084():
    code, out = tool("check_covenant084", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 12, out


def test_covenant084_wiring():
    """Every place the acts are chosen calls the covenant; the day's turn runs in every path (Bent.day);
    a fight to the death is nobody else's; the commands, the screens and Help know of it."""
    lazy = (GAME / "sim" / "core" / "lazy.gd").read_text()
    assert '"res://sim/systems/covenant.gd"' in lazy
    sim = lambda f: (GAME / "sim" / f).read_text()
    assert 'covenant.gd").day(world, defs)' in sim("systems/bent.gd")
    assert 'covenant.gd").minute(world, defs)' in sim("sim.gd")
    assert 'covenant.gd").on_work(world, defs, e, pid)' in sim("systems/work.gd")
    assert 'covenant.gd").process_refusal(world, defs, e, pid)' in sim("systems/work.gd")
    assert 'covenant.gd").on_cast(world, defs, e,' in sim("systems/magic.gd")
    assert 'covenant.gd").on_sleep(world, defs, pc)' in sim("core/commands.gd")
    assert '"stones"' in sim("core/commands.gd")
    assert 'covenant.gd").act(world, defs, thief, "steal"' in sim("systems/theft.gd")
    assert '"word")' in sim("systems/social.gd")
    assert 'covenant.gd").keeps(world, defs, e, "cast")' in sim("systems/strain.gd")
    combat = sim("systems/combat.gd")
    for s in ['act(world, defs, attacker, "blade")', 'act(world, defs, attacker, "hunt")', 'act(world, defs, e, "flee")',
              'Lazy.l(COVENANT).pair(world, attacker, target)', 'Lazy.l(COVENANT).in_duel(world, e)']:
        assert s in combat, s
    cmds = sim("core/commands.gd")
    for c in ['"set_covenant":', '"leave_village":', '"challenge_head":']:
        assert c in cmds, c
    main = (GAME / "view" / "main.gd").read_text()
    for s in ["func _covenant_rows(", "func _open_covenant(", "func _challenge_row(", '"covenant_broken":', '"challenged":',
              '"entered_place":']:
        assert s in main, s
    ev = (GAME / "view" / "event_text.gd").read_text()
    for k in ['"covenant_broken":', '"covenant_set":', '"challenged":', '"duel_begun":']:
        assert k in ev, k
    assert "[b]Covenants[/b]" in (GAME / "view" / "help.gd").read_text()
    assert '"challenged": true' in sim("systems/history.gd")
