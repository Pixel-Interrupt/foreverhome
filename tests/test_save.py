"""The save layer's guarantees (game/tools/check_save.gd runs each scenario), and the
rule that every world format has a fixture save that must keep loading."""
import re

from conftest import GAME, ROOT, tool


def test_save_scenarios(tmp_path):
    code, out = tool("check_save", "--dir", str(tmp_path), "--fixtures", str(ROOT / "fixtures" / "saves"), timeout=600)
    assert code == 0 and "ALL PASS" in out, out
    assert out.count("PASS ") >= 18, out


def test_every_world_format_has_a_fixture():
    latest = int(re.search(r"const LATEST := (\d+)", (GAME / "sim/save/migrate.gd").read_text()).group(1))
    names = [p.name for p in (ROOT / "fixtures" / "saves").glob("*.json")]
    for v in range(1, latest + 1):
        assert any(n.startswith(f"v{v}_") for n in names), f"no fixture save for world format {v}"
