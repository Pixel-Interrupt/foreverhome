"""Walls, lanterns, burning and razing (0.77 Viking): the palisade a short climb and the stone
wall a long one, a climber who can't fight; the standing lantern on charcoal; the glow-lantern
charged by a cast; a building set alight with a torch, catching, beaten out in time; rain and
stone slow it; neighbours drop their work to fight it; burned down it is a ruin, its stores lost
through the ledger, raised again; the border shrinks; razed, struck off, salted (nothing grows,
nobody settles), word of it and dread; a save mid-fire (game/tools/check_fire077.gd)."""
from conftest import tool


def test_fire077():
    code, out = tool("check_fire077", timeout=1800)
    assert code == 0 and "ALL PASS" in out, out
