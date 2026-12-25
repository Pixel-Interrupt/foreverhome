"""Pets come to you when they're hungry (0.72; playtest: "I forgot to feed my cat and it died -
let's have the cat walk up to and around you when it's hungry, and then if it's starving get it to
meow at you in a talk dialogue with some 'maybe it's hungry' text. Do it for dogs too, and any
other pets we add"): a hungry cat comes to the player and goes round them, a fed one doesn't; a
starving one calls once a spell and never in a fight; Feed it feeds it from the pack or the stores
at home; a dog has its own words; a village's cat goes to its own people, who feed it; a kind
made a pet in the data alone gets all of it (game/tools/check_pets072.gd)."""
from conftest import GAME, tool


def test_pets072():
    code, out = tool("check_pets072", timeout=900)
    assert code == 0 and "ALL PASS" in out, out


def test_pets072_data():
    import json
    for f, kind, sound in (("livestock.json", "cat", "Meow!"), ("wild.json", "dog", "Woof!")):
        animals = json.loads((GAME / "data" / "animals" / f).read_text())["animals"]
        pet = next(a for a in animals if a["id"] == kind)["pet"]
        assert pet["sound"] == sound and pet["call"] and pet["starving_below"] < pet["hungry_below"]
    src = (GAME / "sim" / "systems" / "pets.gd").read_text()
    for kind in ('"cat"', '"dog"'):
        assert kind not in src   # nothing names a kind: any pet in the data gets it
