extends SceneTree
## 0.97: the first place on a made map is a village like any other (the designer, 2026-12-21: it
## "becomes an ordinary village of a drawn kind": laid out like any other village, its kind drawn
## by the same rule and weights, its site style and layout, its folk, who don't already know the
## player). Place id "homestead" kept (saves depend on it); the hand-made maps unchanged.
##   1. on made maps the first place has a drawn kind, a name in its culture, a village's area, its
##      kind's buildings, and folk of its kind; no friend of the player, no work offered for them,
##      and the spawn on open ground inside it;
##   2. the kinds vary from seed to seed, by the same draw as the others;
##   3. a made world begins with the player joining it (one of its people heads it), arrived as a
##      newcomer (inside it, with a bed or a tent), and nobody there knows them;
##   4. saved and loaded, the world is the same;
##   5. the new-world screen's card for it is drawn like the other villages' (its ways);
##   6. the hand-made map's first place is as it was (the clearing, Hale and Tamsin);
##   7. the new-world screen suggests the start village's name in its culture, as the world names an
##      unnamed village (a hash of the place and the seed: no draw), and defaults to its own name.
##   godot --headless --path game --script res://tools/check_first097.gd [-- --only <scenario>]
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Siting := preload("res://sim/systems/siting.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Social := preload("res://sim/systems/social.gd")
const StartCards := preload("res://sim/systems/start_cards.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Tongues := preload("res://sim/systems/tongues.gd")
const NewWorld := preload("res://view/new_world_screen.gd")
const Words := preload("res://sim/core/words.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-21T00:00:00Z"
const SEEDS := [3, 7, 11, 21, 42, 77]

var defs
var failed := 0

const SCENARIOS := ["a_made_maps_first_place_is_a_village", "its_kind_is_drawn_like_the_rest", "a_made_world_begins_as_a_joiner",
		"a_reload_is_the_same", "its_card_reads_like_the_others", "the_hand_made_map_is_as_it_was",
		"the_screen_suggests_names_of_its_culture", "the_start_goes_anywhere_its_kind_suits",
		"a_far_land_has_only_its_villages"]


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(args.get("only", ""))
	for n in SCENARIOS:
		if only != "" and n != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(n)
		if msg != "":
			failed += 1
		print(("PASS " if msg == "" else "FAIL ") + n + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _made(sd: int) -> Dictionary:
	Mapgen._made = {}
	return Mapgen.make(defs, sd)


func _world(sd: int, opts := {}) -> World:
	Mapgen._made = {}
	var w := World.new()
	w.found(defs, sd, UTC, true, {"map": "made"}.merged(opts, true))
	w._defs = defs
	return w


func _kind_def(id: String) -> Dictionary:
	for k in Mapgen.cfg(defs).get("kinds", []):
		if String(k.id) == id:
			return k
	return {}


func _rect(a: Array) -> Rect2i:
	return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))


## What is wrong with seed sd's made map's first place as a village, or "".
func _first_place_wrong(sd: int, src: Dictionary) -> String:
	var meta: Dictionary = src.meta
	var first := {}
	for p in meta.places:
		if String(p.id) == "homestead":
			first = p
	if first.is_empty():
		return "seed %d: no place 'homestead'" % sd
	if bool(first.get("unnamed", false)) or Villages.placeholder(defs, String(first.label)):
		return "seed %d: the first place has no name of its own ('%s')" % [sd, first.label]
	if String(first.get("tongue", "")) == "":
		return "seed %d: the first place has no naming culture" % sd
	var kid := String(src.kinds.get("homestead", ""))
	var kd := _kind_def(kid)
	if kd.is_empty():
		return "seed %d: the first place has no kind of the data's ('%s')" % [sd, kid]
	var area := _rect(first.area)
	var mid: Vector2i = area.position + area.size / 2
	if area.size != Vector2i(31, 23):
		return "seed %d: the first place's area is %s, not a village's" % [sd, area.size]
	var types := {}
	for s in meta.structures:
		var pos := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if area.has_point(pos):
			types[String(s.type)] = int(types.get(String(s.type), 0)) + 1
	if int(types.get("campfire", 0)) < 1 or int(types.get("hut", 0)) < 1:
		return "seed %d: the first place lacks a fire or a hut: %s" % [sd, types]
	var builds: Array = kd.build
	var stood := builds.filter(func(t): return types.has(String(t)))
	if stood.size() * 2 < builds.size():
		return "seed %d (%s): few of its kind's buildings stand: %s of %s" % [sd, kid, types, builds]
	var folk := []
	for b in meta.bonds:
		if String(b.type) == "home" and String(b.b) == "homestead":
			folk.append(String(b.a))
	var lo := int(kd.folk[0])
	if folk.size() < mini(lo, 2):
		return "seed %d (%s): %d people, its kind has %s" % [sd, kid, folk.size(), kd.folk]
	for b in meta.bonds:
		if (String(b.a) == "pc" or String(b.b) == "pc"):
			return "seed %d: a bond with the player at founding: %s" % [sd, b]
	for o in meta.opinions:
		if (String(o.to) == "pc" or String(o.from) == "pc") and int(o.value) > 10:
			return "seed %d: someone starts thinking %d of the player (%s)" % [sd, int(o.value), o]
	for mp in meta.people:
		if not (mp.get("offers_work", {}) as Dictionary).is_empty():
			return "seed %d: %s offers work of their own" % [sd, mp.name]
	var sp := Vector2i(int(meta.spawn[0]), int(meta.spawn[1]))
	if not area.has_point(sp):
		return "seed %d: the spawn %s is outside the first village %s" % [sd, sp, area]
	for s in meta.structures:
		var fp: Array = defs.get_def("structures", String(s.type)).footprint
		if Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).has_point(sp):
			return "seed %d: the spawn is under a %s" % [sd, s.type]
	var want := int(Mapgen.cfg(defs).get("villages", 10)) + 2
	if meta.places.size() != want:
		return "seed %d: %d places, not %d (the villages, the first, and the hermit's)" % [sd, meta.places.size(), want]
	print("  seed %d: %s, %s (%s), %d people, %s, at %s" % [sd, first.label, kid, first.tongue, folk.size(), types, mid])
	return ""


func a_made_maps_first_place_is_a_village() -> String:
	for sd in SEEDS.slice(0, 3):
		var src := _made(sd)
		var bad := _first_place_wrong(sd, src)
		if bad != "":
			return bad
	return ""


## Over many seeds the first village's kind is no one kind (the same draw as the rest, by weight),
func its_kind_is_drawn_like_the_rest() -> String:
	var seen := {}
	for sd in SEEDS:
		var src := _made(sd)
		var kid := String(src.kinds.get("homestead", ""))
		if kid == "":
			return "seed %d: no kind" % sd
		seen[kid] = int(seen.get(kid, 0)) + 1
		var a: Array = []
		for p in src.meta.places:
			if String(p.id) == "homestead":
				a = p.area
	print("  kinds over %d seeds: %s" % [SEEDS.size(), seen])
	if seen.size() < 3:
		return "the first village's kind hardly varies: %s" % seen
	return ""


func a_made_world_begins_as_a_joiner() -> String:
	for sd in [7, 11]:
		var w := _world(sd)
		var pc = w.pc_entity()
		if Places.home_id(w, pc) != "homestead":
			return "seed %d: the player's home is '%s'" % [sd, Places.home_id(w, pc)]
		if not w.homestead_history.any(func(ev): return ev.kind == "joined") or w.homestead_history.any(func(ev): return ev.kind == "founded"):
			return "seed %d: the start should be joined, not founded: %s" % [sd, w.homestead_history.map(func(ev): return ev.kind)]
		var label := ""
		for mp in w.map.places:
			if String(mp.id) == "homestead":
				label = String(mp.get("map_label", ""))
		if Villages.name_of(w, "homestead") != label:
			return "seed %d: the world calls its first village %s, the map %s" % [sd, Villages.name_of(w, "homestead"), label]
		var h = Places.head_of(w, defs, "homestead")
		if h == null or int(h.id) == int(w.pc):
			return "seed %d: one of its people should head it (%s)" % [sd, h.name if h != null else "nobody"]
		var area := Places.area(w, "homestead")
		if not area.has_point(pc.pos) or w.structure_at(pc.pos) != null or not w.map.walkable(pc.pos):
			return "seed %d: the player should arrive inside it on open ground: %s in %s" % [sd, pc.pos, area]
		if pc.pos != Villages.arrival_spot(w, "homestead"):
			return "seed %d: the player isn't where a newcomer arrives: %s, not %s" % [sd, pc.pos, Villages.arrival_spot(w, "homestead")]
		var has_tent: bool = pc.inventory.any(func(s): return String(s.item) == "tent")
		if pc.bed == null and not has_tent:
			return "seed %d: no bed and no tent" % sd
		for o in Places.members(w, "homestead"):
			if o.id == w.pc:
				continue
			if float(w.opinions.get(Vector2i(o.id, w.pc), 0.0)) > 10.0:
				return "seed %d: %s starts thinking %d of the player" % [sd, o.name, int(w.opinions[Vector2i(o.id, w.pc)])]
			if not Social.bonds_between(w, o.id, w.pc, "friend").is_empty():
				return "seed %d: %s starts as the player's friend" % [sd, o.name]
		var bad := Invariants.check(w, defs)
		if not bad.is_empty():
			return "seed %d: %s" % [sd, "; ".join(bad)]
		print("  seed %d: joined %s (%s), headed by %s, %d there, bed %s" % [sd, Villages.name_of(w, "homestead"), w.made_kinds.get("homestead", ""),
				h.name, Places.members(w, "homestead").size(), pc.bed if pc.bed != null else "tent"])
	return ""


func _text(w) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func a_reload_is_the_same() -> String:
	var w := _world(11)
	var a := _text(w)
	var r: Dictionary = Codec.from_dict(JSON.parse_string(a), defs)
	if String(r.error) != "":
		return r.error
	var w2 = r.world
	w2._defs = defs
	var b := _text(w2)
	if a != b:
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "a reload changed the save at %d: ...%s... vs ...%s..." % [i, a.substr(maxi(0, i - 80), 160), b.substr(maxi(0, i - 80), 160)]
	if Villages.name_of(w2, "homestead") != Villages.name_of(w, "homestead") or Places.home_id(w2, w2.pc_entity()) != "homestead":
		return "a reload lost the first village or the player's home in it"
	var h1 = Places.head_of(w, defs, "homestead")
	var h2 = Places.head_of(w2, defs, "homestead")
	if h1 == null or h2 == null or int(h1.id) != int(h2.id):
		return "a reload changed who heads it"
	return ""


## The new-world screen's cards (a preview world, the player left out): the first village's reads
## its people and its ways (Bent) as the others' do.
func its_card_reads_like_the_others() -> String:
	for sd in [7, 21]:
		var w := _world(sd)
		Bent.day(w, defs)
		var cards := StartCards.cards(w, defs, true)
		var first := {}
		var others_ways := 0
		var others := 0
		for c in cards:
			if String(c.id) == "homestead":
				first = c
			elif String(c.id) != "hermitage" and int(c.n) > 0:
				others += 1
				if String(c.bent) != "":
					others_ways += 1
		if first.is_empty():
			return "seed %d: no card for the first village" % sd
		if int(first.n) < 2 or (first.names as Array).is_empty():
			return "seed %d: the first village's card has no folk: %s" % [sd, first]
		if String(first.bent) == "" and others_ways * 2 > others:
			return "seed %d: the first village's card has no ways where most do (%d of %d): %s" % [sd, others_ways, others, first]
		if String(first.name) != Villages.name_of(w, "homestead") or Villages.placeholder(defs, String(first.name)):
			return "seed %d: the card's name: %s" % [sd, first.name]
		print("  seed %d: %s: %s; %d people; %s" % [sd, first.name, first.bent, int(first.n), first.names])
	return ""


func the_hand_made_map_is_as_it_was() -> String:
	var w := World.new()
	w.found(defs, 7, UTC, true, {"founds": true})
	var names := Places.members(w, "homestead").filter(func(e): return e.id != w.pc).map(func(e): return String(e.name))
	names.sort()
	if names != ["Hale", "Tamsin"]:
		return "the hand-made map's first place should keep Hale and Tamsin: %s" % [names]
	var pc = w.pc_entity()
	if pc.pos != w.map.spawn:
		return "the old start begins at the map's spawn"
	return ""


## The new-world screen (no tree: its choosing alone) on seeds 7 and 21: the name field starts as
## the start village's own name; each "Suggest another" is a name of that village's naming culture
## (its style's heads and tails), none the same, none another place's, the same on a second screen,
## and the screen's own rng untouched.
func _screen(sd: int):
	var nw = NewWorld.new()
	nw.defs = defs
	nw.choice = {"seed": sd, "seed_text": str(sd), "cell": NewWorld.default_cell(sd), "start_place": "homestead", "village_name": "", "name": "Ash"}
	Mapgen._made = {}
	nw.make_map_now()
	return nw


func the_screen_suggests_names_of_its_culture() -> String:
	for sd in [7, 21]:
		var nw = _screen(sd)
		var place := {}
		for p in nw._meta().places:
			if String(p.id) == "homestead":
				place = p
		var tongue := String(place.get("tongue", ""))
		if tongue == "" or String(nw.choice.village_name) != String(place.label):
			nw.free()
			return "seed %d: the name field should start as the village's own name (%s, %s)" % [sd, nw.choice.village_name, place.label]
		var names: Array = Villages.style_names(defs, Tongues.place_style(defs, tongue))
		var others := {}
		for p in nw._meta().places:
			if String(p.id) != "homestead":
				others[String(p.label).to_lower()] = true
		var rs: int = nw.rng.state
		var got := []
		for i in 4:
			nw.choice.village_name = nw.suggest_village()
			got.append(String(nw.choice.village_name))
		var again = _screen(sd)
		var got2 := []
		for i in 4:
			again.choice.village_name = again.suggest_village()
			got2.append(String(again.choice.village_name))
		var rs_after: int = nw.rng.state
		nw.free()
		again.free()
		if rs_after != rs:
			return "seed %d: suggesting drew on the screen's rng" % sd
		for n in got:
			if not names.has(n):
				return "seed %d: %s is not a %s name (%s)" % [sd, n, tongue, got]
			if others.has(n.to_lower()) or n == String(place.label):
				return "seed %d: %s is taken" % [sd, n]
		for i in range(1, got.size()):
			if got[i] == got[i - 1]:
				return "seed %d: the same name twice running: %s" % [sd, got]
		if got != got2:
			return "seed %d: two screens suggest differently: %s, %s" % [sd, got, got2]
		print("  seed %d: %s (%s): suggests %s" % [sd, place.label, tongue, Words.and_list(PackedStringArray(got))])
	return ""


## The designer (2026-12-21): the start village goes "anywhere" its kind suits, not only the west.
func the_start_goes_anywhere_its_kind_suits() -> String:
	var spots := []
	var out_west := 0
	for sd in SEEDS:
		var src := _made(sd)
		var a: Array = []
		for p in src.meta.places:
			if String(p.id) == "homestead":
				a = p.area
		var mid: Vector2i = _rect(a).get_center()
		spots.append(mid)
		if mid.x >= int(int(src.meta.size[0]) * 0.38):
			out_west += 1
	print("  first villages at %s" % [spots])
	if out_west == 0:
		return "every start is still in the west: %s" % [spots]
	return ""


## The designer (2026-12-21): a far land built from its summary has only the villages it was said
## to have; the first of them is where a band comes in (the place id "homestead"), by its own name.
func a_far_land_has_only_its_villages() -> String:
	var wishes := []
	for i in 6:
		wishes.append({"name": "Wishton %d" % i, "kind": ["fishers", "farmers", "hunters"][i % 3], "folk": 2, "food": 1.0})
	Mapgen._made = {}
	var src: Dictionary = Mapgen.make(defs, 21, wishes)
	var villages := []
	var home_label := ""
	for pl in src.meta.places:
		if String(pl.id) == "hermitage":
			continue
		villages.append(String(pl.label))
		if String(pl.id) == "homestead":
			home_label = String(pl.label)
	if villages.size() != wishes.size():
		return "the far land has %d villages for %d promised: %s" % [villages.size(), wishes.size(), villages]
	if home_label != "Wishton 0":
		return "the far land's first place is %s, not its first promised village" % home_label
	return ""
