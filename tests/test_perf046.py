"""0.46, a quicker skip: ten years skipped on seeds 3 and 11 give the very same world, to the
byte, as on 0.45.0 before the speed work (game/tools/check_perf046.gd). A deliberate change
to what a skip does re-records the digests there (`-- --record`)."""
import pytest

from conftest import tool


@pytest.mark.fingerprint
def test_perf046():
    code, out = tool("check_perf046", timeout=1500)
    assert code == 0 and "ALL PASS" in out, out
