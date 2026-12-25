"""0.84 (dream): the tutorial dream (game/tools/check_dream084.gd; game/sim/systems/dreaming.gd).

A new character may dream first: a tiny island of its own with four kind folk, where the core of the
game is shown one step at a time and nothing can hurt you (needs held above their first stage, no
death, no sickness, no beasts, raids, bands or traders). The steps advance on the acts themselves.
The dream is never saved; waking carries nothing back (the apprenticeship follows it), and building one
changes nothing in the real world, so a world founded without dreaming is the world founded today."""
from conftest import GAME, tool


def test_dream084():
    code, out = tool("check_dream084", timeout=1200)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 7, out


def test_dream084_wiring():
    """The dream is guarded where it must be: never saved or exported, no need past FLOOR, no death,
    no sickness, the hour's trouble not run; the steps seen from World.record and the minute; the
    screen offers it after Begin and after a new character (here or on a new land), and keeps saves and the menu off it."""
    sim = lambda f: (GAME / "sim" / f).read_text()
    assert '"res://sim/systems/dreaming.gd"' in sim("core/lazy.gd")
    world = sim("state/world.gd")
    assert "var dreaming := {}" in world
    assert 'dreaming.gd").saw(self, ev)' in world
    assert 'elif opts.has("src"):' in world
    store = sim("save/store.gd")
    assert "static func is_dream(w)" in store
    assert store.count("is_arena(w) or is_dream(w)") == 2
    assert "dreaming" in sim("save/export.gd")
    assert "clampf(level, least, 100.0)" in sim("systems/needs.gd")
    assert "nobody dies in the tutorial dream" in sim("systems/needs.gd")
    assert "Nothing ails anyone in a dream." in sim("systems/disease.gd")
    s = sim("sim.gd")
    assert "const DREAM_STILL" in s and "if p in DREAM_STILL and not world.dreaming.is_empty():" in s
    assert 'dreaming.gd").minute(world, defs)' in s
    main = (GAME / "view" / "main.gd").read_text()
    assert main.count("_dream().offer()") == 3   # (0.94: and after a new character on a new land)
    assert main.count("_saves_held or _in_dream()") == 2
    assert "dream_ui.open_pause()" in main and "dream_ui.watch()" in main
    hud = (GAME / "view" / "hud.gd").read_text()
    for k in ['"do": do_button', '"eat": eat_button', '"drink": drink_button', '"rest": sleep_button', 'tutor["pad"] = pad']:
        assert k in hud, k
    codec = sim("save/codec.gd")
    assert "dreaming" not in codec   # an old save never sees it: the dream has no save form
