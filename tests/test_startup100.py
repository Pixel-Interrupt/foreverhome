"""1.0 (startup_100): the world loads while the game's scripts compile (view/early_load.gd), and the
APK carries the release engine in a debuggable app (scripts/build_apk.sh).

On the phone the early loader's world load stalled until the whole compile had finished whenever it
reached a script through Lazy that it hadn't compiled itself (dismantle.gd, then traits.gd: 6 s
instead of 1.7), so it compiles everything Lazy reaches. These hold that list complete, and that the
real start-up path (view/boot.tscn) takes the early world and plays."""
import os
import re
import shutil
import signal
import subprocess
import time

import pytest

from conftest import GAME, GODOT, ROOT, godot


def _paths(text: str) -> set:
    return set(re.findall(r'"(res://[^"]+\.gd)"', text))


def _load_time() -> set:
    src = (GAME / "view" / "early_load.gd").read_text()
    block = src[src.index("const LOAD_TIME"):]
    return _paths(block[:block.index("]\n")])


def test_the_early_loader_covers_every_lazy_script():
    lazy = (GAME / "sim" / "core" / "lazy.gd").read_text()
    warm = _paths(lazy[lazy.index("const WARM"):])
    missing = warm - _load_time()
    assert not missing, "view/early_load.gd LOAD_TIME lacks Lazy.WARM's %s" % sorted(missing)


def test_the_early_loader_covers_what_loading_a_save_reaches():
    reached = set()
    for f in (GAME / "sim" / "save").glob("*.gd"):
        reached |= set(re.findall(r'Lazy\.l\("(res://[^"]+\.gd)"\)', f.read_text()))
    reached.add("res://sim/systems/atlas.gd")   # (store.gd's ATLAS_SCRIPT)
    missing = reached - _load_time()
    assert not missing, "view/early_load.gd LOAD_TIME lacks %s" % sorted(missing)


def test_the_build_makes_the_release_engine_debuggable():
    src = (ROOT / "scripts" / "build_apk.sh").read_text()
    assert "android_release.apk" in src and "android_debug.apk" in src
    assert "libgodot_android.so" in src and "custom_template/debug=" in src
    assert "isn't debuggable" in src and "isn't the release template's" in src
    # the committed preset names no template (the build sets it for its own run, then puts it back)
    presets = (GAME / "export_presets.cfg").read_text()
    assert 'custom_template/debug=""' in presets


def test_the_start_up_path_takes_the_early_world(tmp_path):
    code, out = godot("--quit-after", "30", "res://view/main.tscn", "--", "--world-dir", str(tmp_path))
    assert code == 0, out   # a world founded and saved, as a first launch does
    seq = (tmp_path / "world.json").read_text()
    if not shutil.which(GODOT):
        pytest.skip("no godot")
    p = subprocess.Popen([GODOT, "--headless", "--path", str(GAME), "--", "--world-dir", str(tmp_path)],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT,
                         start_new_session=True)
    lines, done = [], False
    deadline = time.time() + 900
    try:
        for line in p.stdout:
            lines.append(line)
            if "startup: title after" in line or "startup: playable" in line:
                done = True
                break
            if time.time() > deadline:
                break
    finally:
        os.killpg(p.pid, signal.SIGKILL)   # (the game runs on: killed by its own process group)
        p.wait()
    out = "".join(lines)
    assert done, out[-3000:]
    assert "SCRIPT ERROR" not in out, out[-3000:]
    assert "the early loader compiled" in out, out[-3000:]
    assert "the world loaded while the scripts compiled" in out, out[-3000:]
    assert "can't be opened" not in out and "has problems" not in out, out[-3000:]
    # the early load saves nothing: the world on disk is the one the first launch wrote
    assert (tmp_path / "world.json").read_text() == seq
