"""Shared helpers: run the headless Godot tools."""
import os
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
GODOT = os.environ.get("GODOT", "godot")


def godot(*args, timeout=180, path=True):
    """Run Godot headless; returns (exit code, combined output)."""
    if not shutil.which(GODOT):
        pytest.skip("Godot is not installed")
    cmd = [GODOT, "--headless"] + (["--path", str(GAME)] if path else []) + list(args)
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=ROOT)
    out = p.stdout + p.stderr
    # Godot check scripts don't fail on a script error by themselves.
    assert "SCRIPT ERROR" not in out, out
    return p.returncode, out


def tool(name, *args, **kw):
    return godot("--script", f"res://tools/{name}.gd", "--", *args, **kw)


# --- longest first (0.49: the release pipeline) -------------------------------------------------
# Side by side under pytest-xdist the suite takes as long as its slowest worker, so the longest
# tests are handed out first. Each test's last time is kept outside the repo, shared by every
# worktree on the machine (FH_TEST_DURATIONS to put it elsewhere); without it, file order.
import json  # noqa: E402

DURATIONS = Path(os.environ.get("FH_TEST_DURATIONS", Path.home() / ".cache" / "foreverhome" / "test_durations.json"))
_seen: dict = {}


def _known() -> dict:
    try:
        return json.loads(DURATIONS.read_text())
    except (OSError, ValueError):
        return {}


def pytest_collection_modifyitems(config, items):
    known = _known()
    if known:
        items.sort(key=lambda it: -float(known.get(it.nodeid, 30.0)))


def pytest_runtest_logreport(report):
    if report.when == "call" and report.passed:
        _seen[report.nodeid] = round(report.duration, 1)


def pytest_sessionfinish(session):
    if hasattr(session.config, "workerinput") or not _seen:
        return   # a worker: the controller has every report
    known = _known()
    known.update(_seen)
    try:
        DURATIONS.parent.mkdir(parents=True, exist_ok=True)
        tmp = DURATIONS.with_suffix(".tmp")
        tmp.write_text(json.dumps(known, indent=0, sort_keys=True))
        tmp.replace(DURATIONS)
    except OSError:
        pass
