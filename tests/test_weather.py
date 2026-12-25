"""Weather (0.31): rain, storms, snow and drought, and their effects on warmth, fields and
saves (game/tools/check_weather.gd)."""
from conftest import tool


def test_weather():
    code, out = tool("check_weather", timeout=300)
    assert code == 0 and "ALL PASS" in out, out
