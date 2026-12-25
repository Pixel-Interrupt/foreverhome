"""The exported game carries its data: export the Android pack and boot it headless
with --self-check, which loads data/ from inside the pack."""
from pathlib import Path

import pytest

from conftest import ROOT, godot

TEMPLATES = Path.home() / ".local/share/godot/export_templates"


@pytest.mark.skipif(not TEMPLATES.exists(), reason="Godot export templates not installed")
def test_exported_pack_loads_its_data(tmp_path):
    pck = tmp_path / "check.pck"
    godot("--export-pack", "Android", str(pck), timeout=300)
    assert pck.exists()
    code, out = godot("--main-pack", str(pck), "--", "--self-check", path=False)
    assert code == 0 and "SELF-CHECK OK" in out, out
