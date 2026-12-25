"""0.66: lead them out (game/tools/check_lead066.gd, sim/systems/sally.gd). After refusing a band's
demand the player can lead the household out against it: only after a refusal; who comes (not one
of a mind to run, a child, the old, the badly hurt); they keep near; they fight when the leader
does and go home after; a band beaten by day doesn't raid that night (one only bloodied still
does); Go home sends them back; an NPC head goes out at good odds and not at bad, in the bubble
and away by the numbers; a save mid-sally goes on exactly."""
from conftest import tool


def test_lead066():
    code, out = tool("check_lead066", timeout=2400)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 11, out
