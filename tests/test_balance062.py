"""0.62: items by what goes in (game/tools/check_balance062.gd). Every item a person wears, fights
with or works with is costed from the data, its making walked back to raw materials at their
gathering time, and held to the balance rules: within a slot a dearer piece is better at
something; the dearest piece is the warmest; the quilted jerkin is the warmest on the body (0.88: leather and studded turn more) and warmer than
a hide cloak; woven wool is warmer than hide; two hands hit harder; damage rises with cost; no
dearer weapon is worse at everything; gear is worth in trade at least what goes into it; the
armour cap and the winter clothing mark hold."""
from conftest import tool


def test_balance062():
    code, out = tool("check_balance062", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
