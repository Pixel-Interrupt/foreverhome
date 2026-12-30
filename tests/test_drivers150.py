"""1.5 (driven_by_lines): every simulation file added from 1.5 on says in its header what need drives it
("Driven by") and what breaks when it is overdone ("Over-optimised"), as do the three of 1.3 the lead's
audit named: the charcoal chore, the lines of traps, and the solitary trait."""
import re
from pathlib import Path

SYSTEMS = Path(__file__).resolve().parent.parent / "game" / "sim" / "systems"
NAMED = ["charring.gd", "snares.gd", "hardening.gd"]


def _header(path):
    """The comments of a file, in one line, without their marks."""
    lines = [ln.strip().lstrip("#").strip() for ln in path.read_text().splitlines() if ln.strip().startswith("##")]
    return " ".join(lines).lower()


def _from_150(path):
    first = path.read_text().splitlines()[1:2]
    m = re.match(r"## (\d+)\.(\d+)", first[0]) if first else None
    return bool(m) and (int(m[1]), int(m[2])) >= (1, 5)


def test_every_new_system_says_what_drives_it():
    files = [p for p in sorted(SYSTEMS.glob("*.gd")) if _from_150(p) or p.name in NAMED]
    assert len(files) > 10
    missing = [p.name for p in files if "driven by" not in _header(p)]
    assert not missing, f"no 'Driven by' line: {missing}"


def test_every_new_system_says_what_breaks_when_overdone():
    files = [p for p in sorted(SYSTEMS.glob("*.gd")) if _from_150(p)] + [SYSTEMS / "snares.gd"]
    missing = [p.name for p in files if "over-optimised" not in _header(p)]
    assert not missing, f"no 'Over-optimised' line: {missing}"
