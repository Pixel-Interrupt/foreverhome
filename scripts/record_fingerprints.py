#!/usr/bin/env python3
"""Re-record the whole-world fingerprints and write them into the checks (0.49: the release pipeline).

    python scripts/record_fingerprints.py "0.49: tier 3, doors, phone speed"

Runs check_perf046 and check_snap047 with --record side by side (~20 min on the dev PC), then puts
the printed digests into the DIGESTS / RELOADED constants of game/tools/check_perf046.gd and
check_snap047.gd, and notes the reason in a comment line above each DIGESTS. Only the lead does
this, once per release, after merging every branch (CLAUDE.md "Releases"): a feature branch
that changes how the world runs leaves the fingerprints failing and says so.

A fingerprint is the proof that a change made only for speed changed nothing: never record
over a failure in a speed-only change; find out what changed instead.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
GODOT = os.environ.get("GODOT", "godot")
CHECKS = ["check_perf046", "check_snap047"]


def run_all() -> dict:
    procs = {c: subprocess.Popen([GODOT, "--headless", "--path", str(GAME), "--script", f"res://tools/{c}.gd", "--", "--record"],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT) for c in CHECKS}
    out = {}
    for c, p in procs.items():
        out[c] = p.communicate(timeout=3600)[0]
        if "SCRIPT ERROR" in out[c] or "ALL PASS" not in out[c]:
            sys.exit(f"{c} did not finish cleanly:\n{out[c][-3000:]}")
    return out


def put_digests(path: Path, printed: str, reason: str) -> list:
    src = path.read_text()
    start = src.index("const DIGESTS := {")
    end = src.index("\n}", start)
    block = src[start:end]
    changed = []
    for key, digest in re.findall(r'^\t("?[\w]+"?): "([0-9a-f]{64})",$', printed, re.M):
        m = re.search(r'(\t' + re.escape(key) + r': ")([0-9a-f]{64})(",)', block)
        if not m:
            sys.exit(f"{path.name}: no DIGESTS entry for {key}")
        if m.group(2) != digest:
            changed.append(key)
            block = block[:m.start(2)] + digest + block[m.end(2):]
    m = re.search(r'^\tRELOADED: (\[.*\])$', printed, re.M)
    src = src[:start] + block + src[end:]
    if m:
        line = re.search(r'^const RELOADED := (\[[^\]]*\])', src, re.M)
        if line.group(1) != m.group(1):
            changed.append("RELOADED")
            src = src[:line.start(1)] + m.group(1) + src[line.end(1):]
    if changed:
        src = src.replace("const DIGESTS := {", f"## Re-recorded: {reason} ({', '.join(changed)})\nconst DIGESTS := {{", 1)
        path.write_text(src)
    return changed


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    reason = " ".join(sys.argv[1:])
    printed = run_all()
    for c in CHECKS:
        changed = put_digests(GAME / "tools" / f"{c}.gd", printed[c], reason)
        print(f"{c}: {'re-recorded ' + ', '.join(changed) if changed else 'unchanged'}")
