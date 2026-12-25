"""Groups and leaders (Slice 6): bands from hungry leavers, raids and defence in numbers,
a group's members defending its leader, overthrow by succession rule, "join us", saves and
invariants, and (0.79) an old company dissolved on load (game/tools/check_groups.gd)."""
from conftest import ROOT, tool


def test_groups():
    code, out = tool("check_groups", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=900)
    assert code == 0 and "ALL PASS" in out, out
