"""0.47 speed: every change made for speed leaves the world exactly as it was. The player's day-6132
world (when their export is on this machine) and a fresh one are walked with the d-pad's steps,
saved and reloaded halfway, walked turn about, and through a night; each ends with the digest
recorded on 0.46.0 before the work (game/tools/check_snap047.gd)."""
import pytest

from conftest import tool


@pytest.mark.fingerprint
def test_snap047():
    code, out = tool("check_snap047", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out


def test_every_lazy_script_is_warmed_at_start():
    """Lazy.WARM (loaded while the boot screen shows) lists every script the simulation reaches
    through Lazy.l, so none is compiled for the first time in the middle of a walk."""
    import re
    from conftest import GAME
    lazy = (GAME / "sim" / "core" / "lazy.gd").read_text()
    warm = set(re.findall(r'"(res://[^"]+)"', lazy[lazy.index("const WARM"):]))
    used = set()
    for f in (GAME / "sim").rglob("*.gd"):
        used |= set(re.findall(r'Lazy\.l\("(res://[^"]+)"\)', f.read_text()))
    assert used - warm == set(), sorted(used - warm)
    for path in warm:
        assert (GAME / path[len("res://"):]).exists(), path
