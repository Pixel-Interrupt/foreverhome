"""0.95 (playtest: villagers sowed in late summer and the frost took every field): villagers sow
only what is likely to ripen before frost; the player is told (game/tools/check_sow095.gd). The
designer's newest world (`FH_PLAYTEST_WORLD`, else the newest pull) has Mabel's late rye refused."""
from conftest import tool
from test_fixes095 import _world


def test_sow095():
    w = _world()
    code, out = tool("check_sow095", *(["--playtest", w] if w else []), timeout=900)
    assert "SCRIPT ERROR" not in out, out
    assert code == 0 and "ALL PASS" in out, out
