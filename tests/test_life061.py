"""0.61 households (game/tools/check_life061.gd): Put away where it belongs reaches only the
stores near you (what belongs further off stays in the pack, and the words say where); villagers
stitch the pelts in their stores into hides while they have fewer than four, in the bubble, the
hourly tier and the day step; a pen's room holds for its own kind (young, chicks and claimed
strays only while the kind's own pen has room). And on the real screen
(game/tools/ui_life061_check.gd): the Put away row and its toast."""
import json

from conftest import GAME, ROOT, godot, tool

# The player's 0.60 world (day 183), where it is on the dev PC: the repo's build/logs, or a worktree's.
_WORLD = ("build", "logs", "phone", "world12.json")
PLAYTEST = next((p.joinpath(*_WORLD) for p in (ROOT, ROOT.parent.parent.parent) if p.joinpath(*_WORLD).exists()), ROOT.joinpath(*_WORLD))


def test_life061():
    args = ["--playtest", str(PLAYTEST)] if PLAYTEST.exists() else []
    code, out = tool("check_life061", *args, timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 11, out


def test_life061_data():
    procs = {}
    for f in (GAME / "data" / "processes").glob("*.json"):
        for d in json.loads(f.read_text())["processes"]:
            procs[d["id"]] = d
    st = procs["stitch_pelts"]
    assert st["villagers_keep"] == 4 and st["outputs"][0]["item"] == "hide"
    assert [i["item"] for i in st["inputs"]] == ["rabbit_pelt"]


def test_life061_every_tier_has_the_arm():
    # an AI goal with no arm in Tiers.step is an idle hour away from the player
    sim = GAME / "sim" / "systems"
    assert '"home_craft":' in (sim / "tiers.gd").read_text()
    assert '"home_craft":' in (sim / "ai.gd").read_text()
    assert "home_crafts.gd\").member_day" in (sim / "chronicle.gd").read_text()


def test_life061_screen(tmp_path):
    code, out = godot("--fixed-fps", "60", "--script", "res://tools/ui_life061_check.gd", "--",
                      "--world-dir", str(tmp_path), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
