"""Architecture rules that make headless simulation and tier transitions possible:
the simulation never touches the scene tree, the screen or global randomness."""
import re

from conftest import GAME

SIM = sorted((GAME / "sim").rglob("*.gd"))


def test_sim_has_scripts():
    assert len(SIM) >= 10


def test_sim_never_touches_nodes_or_the_view():
    banned = ["extends Node", "extends Control", "res://view", "get_tree(", "Input.", "get_node(", "DisplayServer."]
    for f in SIM:
        text = f.read_text()
        for b in banned:
            assert b not in text, f"{f.relative_to(GAME)} uses {b}: the simulation must run headless"


def test_sim_uses_only_the_world_rng():
    # Every random draw must come from world.rng (saved with the world), never the global generator.
    pattern = re.compile(r"(?<![\w.])(randi|randf|randi_range|randf_range|randfn|randomize|seed)\s*\(")
    for f in SIM:
        for n, line in enumerate(f.read_text().splitlines(), 1):
            assert not pattern.search(line), f"{f.relative_to(GAME)}:{n} uses global randomness: {line.strip()}"


def test_data_folder_holds_only_json():
    for f in (GAME / "data").rglob("*"):
        if f.is_file() and not (f.parent.parent.name == "maps" and f.name == "terrain.txt"):
            assert f.suffix == ".json", f"{f.relative_to(GAME)}: data/ holds only .json files (and maps' terrain.txt)"
