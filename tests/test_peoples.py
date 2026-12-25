"""The peoples (design 3; world format 14): humans, elves, dwarves and orcs as data, their
traits through the machinery they hang off, saves and older worlds, who arrives as what,
determinism and the invariants (game/tools/check_peoples.gd)."""
import json
import shutil

from conftest import GAME, ROOT, tool


def test_peoples():
    code, out = tool("check_peoples", "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 16, out


def _peoples_data(tmp_path, fn):
    d = tmp_path / "data"
    shutil.copytree(GAME / "data", d)
    path = d / "peoples" / "peoples.json"
    doc = json.loads(path.read_text())
    fn({p["id"]: p for p in doc["peoples"]})
    path.write_text(json.dumps(doc, indent=1))
    return tool("check_data", "--data", str(d))


def test_a_people_is_born_knowing_no_gated_skill(tmp_path):
    code, out = _peoples_data(tmp_path, lambda p: p["elf"].setdefault("skills", {}).update({"magic": 1}))
    assert code == 1 and "taught-gated" in out, out


def test_one_default_people_and_known_words(tmp_path):
    def break_it(p):
        p["elf"]["default"] = True
        p["dwarf"]["need_rates"] = {"thirst": 0.5}
        p["elf"]["walk"] = {"terrain": {"clouds": 2}}
    code, out = _peoples_data(tmp_path, break_it)
    assert code == 1, out
    assert "exactly one people" in out and "no need \"thirst\"" in out and "\"clouds\"" in out, out
