"""The real start-up path, run twice: the first launch founds a world, every later launch
loads it. (0.1.0 shipped with the second launch broken: only the first had been run.)"""
import json

from conftest import godot


def boot(world_dir):
    return godot("--quit-after", "30", "res://view/main.tscn", "--", "--world-dir", str(world_dir))


def seq(world_dir):
    return json.loads((world_dir / "world.json").read_text())["save_seq"]


def test_first_and_later_launches(tmp_path):
    for launch in range(3):
        code, out = boot(tmp_path)  # conftest fails on any SCRIPT ERROR
        assert code == 0, out
        assert "can't be opened" not in out and "has problems" not in out, out
    assert seq(tmp_path) == 1  # founded once, then loaded unchanged


def test_launch_after_a_killed_save(tmp_path):
    boot(tmp_path)
    (tmp_path / "world.json").rename(tmp_path / "world.json.tmp")  # killed between the renames
    code, out = boot(tmp_path)
    assert code == 0, out
