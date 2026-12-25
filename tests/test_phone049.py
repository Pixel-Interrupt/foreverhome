"""0.49 (the phone's slow frames): an autosave's snapshot taken a slice at a time while time
stands still writes the very file a save writes, a world changed under one is never written
torn, and the caches the speed work keeps answer as the scans they replaced
(game/tools/check_phone049.gd). That the speed work changed nothing in the world is
check_perf046's and check_snap047's digests, unchanged."""
from conftest import tool


def test_phone049():
    code, out = tool("check_phone049", timeout=900)
    assert code == 0 and "ALL PASS" in out, out
