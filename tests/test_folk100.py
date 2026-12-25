"""1.0: villagers' help, company, and projects (game/sim/systems/kindness.gd, sight.gd, ai.gd,
needs.gd, projects.gd; game/tools/check_folk100.gd): help is weighed by how badly the other needs
it; company is sought only once lonely, belonging otherwise coming from life together; and a
village's head sets a project from the weakest part of its draw, worked below chores, which may
send a band."""
from conftest import tool


def test_folk100():
    code, out = tool("check_folk100", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 3, out
