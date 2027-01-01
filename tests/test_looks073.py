"""0.73: every item that is worn or held has a `look` (game/view/gear_art.gd draws it on whoever has
it) or a fallback for its layer: the look's layer is one of vocab LOOK_LAYERS and its shape one the
art knows (an unknown one would fall back to the layer's own; the data shouldn't rely on that);
the fallback rule (GearArt.fallback) covers every kind of wearable, so a new item is never drawn as
nothing. Read from the data and the scripts, no Godot."""
import json
import re

from conftest import GAME

ITEMS = sorted((GAME / "data" / "items").glob("*.json"))
ART = (GAME / "view" / "gear_art.gd").read_text()
VOCAB = (GAME / "sim" / "defs" / "vocab.gd").read_text()


def _items():
    for f in ITEMS:
        for it in json.loads(f.read_text())["items"]:
            yield f.name, it


def _layers():
    m = re.search(r"const LOOK_LAYERS := \[([^\]]*)\]", VOCAB)
    return set(re.findall(r'"([a-z_]+)"', m.group(1)))


def _shapes():
    block = ART[ART.index("const SHAPES := {"):ART.index("\n}\n", ART.index("const SHAPES := {"))]
    return dict(re.findall(r'^\s*"([a-z_]+)": \{"layer": "([a-z]+)"', block, re.M))


def _layer_shapes():
    block = ART[ART.index("const LAYER_SHAPE := {"):]
    block = block[:block.index("}")]
    return dict(re.findall(r'"([a-z]+)": "([a-z_]+)"', block))


def _wearable(it):
    """GearArt.fallback's rule: what is worn or held."""
    tags = it.get("tags", [])
    return ("caster" in it or "weapon" in it or int(it.get("block", 0)) > 0 or "clothing" in tags
            or "pouch" in it or it.get("slot") == "pouch" or "tool" in tags
            or "belt" in it or it.get("slot") == "belt"   # 0.92: the potion belts (sim/systems/belt.gd)
            or (float(it.get("carry_mult", 1)) > 1 and float(it.get("load_slows", 1)) < 0.5))   # 1.6: a pack on the back (TripKit.packs), not a cart


def test_every_wearable_has_a_look():
    missing = [f"{f}:{it['id']}" for f, it in _items() if _wearable(it) and "look" not in it]
    assert not missing, "worn or held, no look (it would fall back to its layer's): " + ", ".join(missing)


def test_looks_name_a_layer_and_a_shape_the_art_knows():
    layers, shapes = _layers(), _shapes()
    bad = []
    for f, it in _items():
        lk = it.get("look")
        if lk is None:
            continue
        if lk.get("layer") not in layers:
            bad.append(f"{it['id']}: layer {lk.get('layer')}")
        elif "shape" in lk and shapes.get(lk["shape"]) != lk["layer"]:
            bad.append(f"{it['id']}: shape {lk['shape']} isn't drawn on the {lk['layer']}")
    assert not bad, "; ".join(bad)


def test_every_layer_has_a_fallback_shape_drawn_there():
    layers, shapes, own = _layers(), _shapes(), _layer_shapes()
    assert layers == set(own), f"layers {sorted(layers)} vs fallbacks {sorted(own)}"
    for layer, shape in own.items():
        assert shapes.get(shape) == layer, f"{layer}'s own shape {shape}"


def test_only_wearables_have_looks():
    stray = [it["id"] for _, it in _items() if "look" in it and not _wearable(it)]
    assert not stray, "a look on something nobody wears or holds: " + ", ".join(stray)
