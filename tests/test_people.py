"""People and bonds (M4): the cast, the AI, requests, wages, obligations, mental breaks
(game/tools/check_people.gd)."""
from conftest import ROOT, tool


def test_people():
    code, out = tool("check_people", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
