"""0.79: Aggressive goes in (game/tools/check_aggr079.gd). In a formation the hard hitters hold
their places only until a foe is near the side or nobody comes (a standoff), then go in, said once
("Holding the line", "Charges!"); the guards keep the middle and the archers their row; the wedge
goes in as one, its first blows close together; in a formation the Team's Aggressive wait doesn't
apply (Loose, it still does); behind a palisade the flanks hold; a fight saved once they are let go
loads and goes on the same."""
from conftest import GAME, tool


def test_aggr079():
    code, out = tool("check_aggr079", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 6, out


def test_the_floaters_are_said():
    # Brief words over the fighter, through the one floating-words path (main.gd _float_event).
    src = (GAME / "view" / "main.gd").read_text()
    body = src[src.index("func _float_event"):]
    for kind, words in (("holds_line", "Holding the line"), ("went_in", "Charges!"), ("held_back", "Waits for the others")):
        i = body.index(f'"{kind}":')
        assert words in body[i:i + 300], kind


def test_the_wait_is_for_loose_only():
    src = (GAME / "sim" / "systems" / "team.gd").read_text()
    assert "not Lazy.l(FORMATIONS).in_formation(world, defs, e)" in src
