#!/usr/bin/env python3
"""Run the suite: the house entry point.

    python run_tests.py                 # the quick run: all but the long simulations and the fingerprints
    python run_tests.py --all           # all but the century: before a release that changes the simulation, and CI
    python run_tests.py --century       # a hundred years in one world (hours): before a public release
    python run_tests.py --fingerprints  # only the whole-world digests (check_perf046, check_snap047)
    python run_tests.py tests/test_x.py -k name   # anything else is passed to pytest: a chosen few

First checks every game script compiles (a few seconds; a check script whose game scripts
don't compile can hang rather than fail), then pytest, side by side with pytest-xdist, the
longest tests first (conftest keeps each test's last time) and the slowest listed at the end.

The lanes (CLAUDE.md "Releases"): a small fix runs its own checks and ships, with --all after
as a soak; a feature branch runs the quick run; the lead merges, re-records the fingerprints
once (scripts/record_fingerprints.py) and runs --all before the build.
"""
import os
import shutil
import subprocess
import sys
from pathlib import Path

if __name__ == "__main__":
    root = Path(__file__).resolve().parent
    godot = os.environ.get("GODOT", "godot")
    if shutil.which(godot):
        p = subprocess.run([godot, "--headless", "--path", str(root / "game"), "--script", "res://tools/compile_check.gd"],
                           capture_output=True, text=True, timeout=600)   # (600: a loaded dev PC took over 120 s)
        if p.returncode != 0 or "OK" not in p.stdout:
            print(p.stdout + p.stderr)
            sys.exit("Game scripts don't compile: fix them first.")
    try:
        import xdist  # noqa: F401
        parallel = ["-n", "auto"]
    except ImportError:
        parallel = []
    args = sys.argv[1:]
    if "--all" in args:
        args.remove("--all")
        which = ["-m", "not century"]
    elif "--century" in args:
        args.remove("--century")
        which = ["-m", "century"]
    elif "--fingerprints" in args:
        args.remove("--fingerprints")
        which = ["-m", "fingerprint"]
    else:
        which = ["-m", "not slow and not fingerprint and not century"]
    paths = [a for a in args if not a.startswith("-") and (root / a.split("::")[0]).exists()]
    sys.exit(subprocess.call([sys.executable, "-m", "pytest", "-q", "--durations=12", *parallel, *which, *args,
                              *([] if paths else ["tests"])], cwd=root))
