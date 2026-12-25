"""0.85 (layout): where villages build (game/tools/check_layout085.gd; sim/systems/layout.gd,
Priorities.site_for, Priorities.plan's walls).

Buildings go up inside a village, on its own ground, not only round its edge; each kind's group comes
from its data (home, food, industry, military); a village grown building by building keeps each group
together, nearer its own than another's; walls go across the roads leaving home, the road their gap,
the road toward the latest trouble first; the corner-sum site is still the tile-by-tile scan's; a few
skipped years build nothing on a road; and a site costs a few milliseconds, only when a plan is chosen."""
from conftest import tool


def test_layout085():
    code, out = tool("check_layout085", "--years", "5", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 6, out
