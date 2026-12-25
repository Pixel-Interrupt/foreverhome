extends SceneTree
## 0.74 (playtest: "When the new people joined my village, they keep taking the beds in the house
## with Brida. If possible let's leave beds open for people with partners when villagers are picking
## beds."): Places.free_bed for someone being given a bed (`for_e`) takes their partner's dwelling
## first when it has room; else it leaves alone a bed held for a partner (one per person at the home
## whose partner sleeps in that dwelling while they sleep elsewhere or have none); else it gives a
## held one rather than none. Asked with no one (is a bed free?) it is as it was. And once a day
## (Places.settle_beds) a couple sleeping in two dwellings at the same home is brought under one
## roof when a bed is free there. 1.1: someone with more than one partner gathers their partners into
## their own dwelling as beds allow, and once gathered nobody moves again.
## tests/test_beds074.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one; `--playtest <world file>` for the player's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const PLACE := "brackenford"   # five huts in a new world, two people

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var names := ["a_newcomer_leaves_the_partners_bed", "a_bedless_partner_holds_one_too", "a_partner_from_elsewhere_holds_none",
			"falls_back_to_a_held_bed", "the_partners_dwelling_first", "a_couple_apart_comes_together",
			"a_swap_in_a_full_house", "a_couple_together_is_never_split", "a_third_house_for_both",
			"asked_with_no_one_it_is_as_it_was", "on_the_playtest_world", "partners_gather_under_the_hubs_roof"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w.checks = true
	w._defs = defs
	return w


var _n := 0

## Someone new living at `place`, with no bed yet.
func _person(w: World, place := PLACE) -> Entity:
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.persistent = true
	_n += 1
	e.name = "Lodger%d" % _n
	e.born = w.time - 30 * Clock.year_seconds(defs.config.calendar)
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	Peoples.become(defs, e, Peoples.default_id(defs))
	var area := Places.area(w, place)
	e.pos = area.get_center()
	e.tier = 2
	w.add(e)
	Social.form(w, "home", e.id, w.place_ids[place])
	w._home_cache = {}
	return e


func _partners(w: World, a, b) -> void:
	Social.form(w, "partner", a.id, b.id)
	w.touch_bonds()


## The dwellings at the place with a bed free, in free_bed's order: [[structure, free, first tile]].
func _rooms(w: World, area: Rect2i) -> Array:
	var out := []
	for dw in Places._dwellings(w, defs, area):
		var r := Places._room(Places.roster(w).taken, dw)
		if int(r[0]) > 0:
			out.append([dw[0], int(r[0]), r[1]])
	return out


func _free_in(w: World, area: Rect2i, s) -> int:
	for r in _rooms(w, area):
		if is_same(r[0], s):
			return int(r[1])
	return 0


## Beds in `s` taken by new people until `leave` are free.
func _fill(w: World, area: Rect2i, s, leave: int) -> void:
	while _free_in(w, area, s) > leave:
		var e := _person(w)
		for r in _rooms(w, area):
			if is_same(r[0], s):
				e.bed = r[2]


func _in(w: World, bed: Vector2i):
	return w.dwelling_at(bed) if bed.x >= 0 else null


## A village whose first dwelling with room (D1) has one bed free, and a couple: A sleeping in D1,
## B (when `b_bed`) in the next dwelling with room (D2), else with no bed. [w, area, d1, d2, a, b].
func _setup(b_bed := true, b_place := PLACE) -> Array:
	var w := _world()
	var area := Places.area(w, PLACE)
	var rooms := _rooms(w, area)
	if rooms.size() < 3:
		return []
	var d1 = rooms[0][0]
	var d2 = rooms[1][0]
	var a := _person(w)
	a.bed = rooms[0][2]
	var b := _person(w, b_place)
	if b_bed:
		b.bed = rooms[1][2] if b_place == PLACE else null
	_partners(w, a, b)
	_fill(w, area, d1, 1)
	return [w, area, d1, d2, a, b]


func a_newcomer_leaves_the_partners_bed() -> String:
	var s := _setup()
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var w: World = s[0]
	var area: Rect2i = s[1]
	if _free_in(w, area, s[2]) != 1:
		return "the setup: one bed free beside A"
	if not is_same(_in(w, Places.free_bed(w, defs, area)), s[2]):
		return "asked with no one, the free bed is still the one beside A"
	var n := _person(w)
	var bed := Places.free_bed(w, defs, area, n)
	if bed.x < 0 or is_same(_in(w, bed), s[2]):
		return "a newcomer took the bed held for A's partner: %s" % bed
	if Places.roster(w).taken.has(bed):
		return "a bed somebody has"
	# and settle_beds gives it so
	Places.settle_beds(w, defs, [n], area)
	if n.bed == null or is_same(_in(w, n.bed), s[2]):
		return "settle_beds put the newcomer beside A: %s" % n.bed
	return ""


func a_bedless_partner_holds_one_too() -> String:
	var s := _setup(false)
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var w: World = s[0]
	var area: Rect2i = s[1]
	var n := _person(w)
	var bed := Places.free_bed(w, defs, area, n)
	if bed.x < 0 or is_same(_in(w, bed), s[2]):
		return "a newcomer took the bed held for A's bedless partner: %s" % bed
	# the bedless partner themselves goes in beside A
	var b = s[5]
	if not is_same(_in(w, Places.free_bed(w, defs, area, b)), s[2]):
		return "the bedless partner not given the bed beside A"
	return ""


func a_partner_from_elsewhere_holds_none() -> String:
	var s := _setup(false, "eastmere")
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var w: World = s[0]
	var area: Rect2i = s[1]
	var n := _person(w)
	var bed := Places.free_bed(w, defs, area, n)
	if not is_same(_in(w, bed), s[2]):
		return "a partner living elsewhere held a bed here: %s" % bed
	return ""


func falls_back_to_a_held_bed() -> String:
	var s := _setup()
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var w: World = s[0]
	var area: Rect2i = s[1]
	for r in _rooms(w, area):
		if not is_same(r[0], s[2]):
			_fill(w, area, r[0], 0)
	var rooms := _rooms(w, area)
	if rooms.size() != 1 or not is_same(rooms[0][0], s[2]):
		return "the setup: only the bed beside A free (%d dwellings with room)" % rooms.size()
	var n := _person(w)
	var bed := Places.free_bed(w, defs, area, n)
	if bed != rooms[0][2]:
		return "with only the held bed free, the newcomer had %s, not it" % bed
	return ""


func the_partners_dwelling_first() -> String:
	var w := _world()
	var area := Places.area(w, PLACE)
	var rooms := _rooms(w, area)
	if rooms.size() < 3:
		return "(the check needs three dwellings with room at %s)" % PLACE
	var c := _person(w)
	c.bed = rooms[2][2]
	var n := _person(w)
	_partners(w, c, n)
	var bed := Places.free_bed(w, defs, area, n)
	if not is_same(_in(w, bed), rooms[2][0]):
		return "not given a bed in the partner's dwelling: %s, the partner's %s" % [bed, c.bed]
	if not is_same(_in(w, Places.free_bed(w, defs, area)), rooms[0][0]):
		return "asked with no one, the first dwelling's"
	return ""


func a_couple_apart_comes_together() -> String:
	var s := _setup()
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var w: World = s[0]
	var a = s[4]
	var b = s[5]
	if is_same(_in(w, a.bed), _in(w, b.bed)):
		return "the setup: apart"
	Sim._beds_day(w, defs)   # the live day's turn (and the day step's, Chronicle._settlement_day, calls the same)
	if not is_same(_in(w, a.bed), _in(w, b.bed)):
		return "still apart after the day's turn: %s, %s" % [a.bed, b.bed]
	var evs := w.events.filter(func(ev): return ev.kind == "moved_beds")
	if evs.size() != 1:
		return "one moved_beds event: %d" % evs.size()
	var said := EventText.sentence(evs[0], w, defs)
	print("  " + said)
	if not said.contains("moved into the hut to sleep beside"):
		return "the words: %s" % said
	Sim._beds_day(w, defs)
	if w.events.filter(func(ev): return ev.kind == "moved_beds").size() != 1:
		return "moved again the next day"
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return str(p)
	return ""


## 1.1 (multi_partner_gather; the designer, 2026-12-23: "yes, partners move into the multi-partner
## hut"). 1.0.1 froze everyone with more than one partner (their partners' beds went back and forth).
## Now A, with partners B and C in two other dwellings, is the hub: B moves into A's dwelling at the
## day's turn (one bed free there), C waits for room, and moves in once a bed comes free; then nobody
## moves again, night after night (no thrashing), and nobody under the hub's roof is swapped out to
## make room for another couple.
func partners_gather_under_the_hubs_roof() -> String:
	var s := _setup()
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var w: World = s[0]
	var area: Rect2i = s[1]
	var d1 = s[2]
	var a = s[4]
	var b = s[5]
	var c := _person(w)
	var rooms := _rooms(w, area).filter(func(r): return not is_same(r[0], _in(w, a.bed)) and not is_same(r[0], _in(w, b.bed)))
	if rooms.is_empty():
		return "(the check needs a third dwelling with room)"
	c.bed = rooms[0][2]
	_partners(w, a, c)
	# C shares a hut of their own with a lodger: moved all the same once there's room
	var lodger := _person(w)
	_put(w, area, _in(w, c.bed), lodger)
	if _free_in(w, area, d1) != 1:
		return "the setup: one bed free in the hub's dwelling (%d)" % _free_in(w, area, d1)
	var a_bed: Vector2i = a.bed
	Sim._beds_day(w, defs)
	if a.bed != a_bed:
		return "the hub keeps their bed: %s -> %s" % [a_bed, a.bed]
	if not is_same(_in(w, b.bed), d1):
		return "B (first partner) should move into the hub's dwelling: %s" % [b.bed]
	if is_same(_in(w, c.bed), d1):
		return "C has no bed free there yet"
	var said := _said(w, "moved_beds")
	if said.size() != 1:
		return "one moved_beds the first night: %d" % said.size()
	print("  " + EventText.sentence(said[0], w, defs))
	# a bed comes free in the hub's dwelling: C moves in at the next turn
	var gone = null
	for o in Places.members(w, PLACE):
		if o != a and o != b and o.bed != null and is_same(_in(w, o.bed), d1):
			gone = o
			break
	if gone == null:
		return "(the check needs a lodger in the hub's dwelling to send off)"
	_send_off(w, gone)
	Sim._beds_day(w, defs)
	if not is_same(_in(w, c.bed), d1) or not is_same(_in(w, b.bed), d1) or a.bed != a_bed:
		return "all three under the hub's roof: %s %s %s" % [a.bed, b.bed, c.bed]
	# stable: a week of nights, and nobody moves
	var beds := [a.bed, b.bed, c.bed, lodger.bed]
	var n := _said(w, "moved_beds").size()
	for i in 7:
		Sim._beds_day(w, defs)
	if [a.bed, b.bed, c.bed, lodger.bed] != beds or _said(w, "moved_beds").size() != n:
		return "beds should hold once gathered: %s -> %s" % [beds, [a.bed, b.bed, c.bed, lodger.bed]]
	if not _said(w, "made_room").is_empty():
		return "nobody swapped: %d" % _said(w, "made_room").size()
	# and none of the three is the one swapped out to make room for another couple
	var mate := _person(w)
	var sw = Places._swapper(w, Fellowship, Places.members(w, PLACE), d1, mate)
	if sw != null and sw in [a, b, c]:
		return "%s, under one roof with a partner, offered for a swap" % sw.name
	var p := Invariants.check(w, defs)
	if not p.is_empty():
		return str(p)
	return ""


## Brackenford with every bed emptied (its own people sent off homeless, out of the way).
## [w, area, d1, d2, the other dwellings].
func _empty_village() -> Array:
	var w := _world()
	var area := Places.area(w, PLACE)
	for o in Places.members(w, PLACE).duplicate():
		_send_off(w, o)
	var dws: Array = Places._dwellings(w, defs, area).map(func(d): return d[0])
	return [w, area, dws[0], dws[1], dws.slice(2)]


func _send_off(w: World, o) -> void:
	o.bed = null
	for bnd in Social.bonds_of(w, o.id, "home"):
		w.bonds.erase(bnd)
	w.touch_bonds()
	w._home_cache = {}


## `e` given a free bed in `s`.
func _put(w: World, area: Rect2i, s, e) -> void:
	for r in _rooms(w, area):
		if is_same(r[0], s):
			e.bed = r[2]
			return


func _turn(w: World, area: Rect2i) -> void:
	Places.settle_beds(w, defs, Places.members(w, PLACE).duplicate(), area)


func _said(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func a_swap_in_a_full_house() -> String:
	var v := _empty_village()
	var w: World = v[0]
	var area: Rect2i = v[1]
	var a := _person(w)
	_put(w, area, v[2], a)
	var b := _person(w)
	_put(w, area, v[3], b)
	_partners(w, a, b)
	_fill(w, area, v[2], 0)
	var g1 := _person(w)   # the first single in B's house by id
	_put(w, area, v[3], g1)
	_fill(w, area, v[3], 0)
	for s in v[4]:
		_fill(w, area, s, 0)
	if not _rooms(w, area).is_empty():
		return "the setup: every bed taken"
	var a_was: Vector2i = a.bed
	_turn(w, area)
	if not is_same(_in(w, a.bed), _in(w, b.bed)) or not is_same(_in(w, a.bed), v[3]):
		return "A not moved in beside B: %s, %s" % [a.bed, b.bed]
	if g1.bed != a_was:
		return "the first single in B's house didn't take A's old bed: %s (A's was %s)" % [g1.bed, a_was]
	var made := _said(w, "made_room")
	if made.size() != 1 or _said(w, "moved_beds").size() != 1:
		return "one moved_beds and one made_room: %d, %d" % [_said(w, "moved_beds").size(), made.size()]
	var words := EventText.sentence(made[0], w, defs)
	print("  " + EventText.sentence(_said(w, "moved_beds")[0], w, defs) + " " + words)
	if words != "%s moved to the other hut to make room." % g1.name:
		return "the words: %s" % words
	return ""


func a_couple_together_is_never_split() -> String:
	var v := _empty_village()
	var w: World = v[0]
	var area: Rect2i = v[1]
	var a := _person(w)
	var b := _person(w)
	_partners(w, a, b)
	var c1 := _person(w)   # a couple in B's house, first by id
	var c2 := _person(w)
	_partners(w, c1, c2)
	var c3 := _person(w)   # and one in A's
	var c4 := _person(w)
	_partners(w, c3, c4)
	for x in [a, c3, c4]:
		_put(w, area, v[2], x)
	for x in [b, c1, c2]:
		_put(w, area, v[3], x)
	var single := _person(w)
	_put(w, area, v[3], single)
	_fill(w, area, v[2], 0)
	for s in v[4]:
		_fill(w, area, s, 0)
	_note_shared(w, PLACE)
	_turn(w, area)
	if not is_same(_in(w, a.bed), _in(w, b.bed)):
		return "A and B still apart"
	if not is_same(_in(w, c1.bed), _in(w, c2.bed)) or not is_same(_in(w, c3.bed), _in(w, c4.bed)):
		return "a couple who shared a house split"
	if not is_same(_in(w, single.bed), v[2]):
		return "the single in B's house not the one swapped: %s" % single.bed
	# nobody to swap with anywhere and no room: they stay apart, and nobody moves
	var u := _empty_village()
	w = u[0]
	area = u[1]
	a = _person(w)
	b = _person(w)
	_partners(w, a, b)
	c1 = _person(w)
	c2 = _person(w)
	_partners(w, c1, c2)
	c3 = _person(w)
	c4 = _person(w)
	_partners(w, c3, c4)
	var t1 := _person(w)   # a trader lodging in each: never swapped
	var t2 := _person(w)
	t1.ai["trader"] = 1
	t2.ai["trader"] = 1
	for x in [a, c3, c4, t1]:
		_put(w, area, u[2], x)
	for x in [b, c1, c2, t2]:
		_put(w, area, u[3], x)
	for s in u[4]:
		_fill(w, area, s, 0)
	var beds := {}
	for o in Places.members(w, PLACE):
		beds[o.id] = o.bed
	_turn(w, area)
	for o in Places.members(w, PLACE):
		if o.bed != beds[o.id]:
			return "with nobody to swap and no room, %s moved: %s -> %s" % [o.name, beds[o.id], o.bed]
	if not _said(w, "moved_beds").is_empty():
		return "an event for no move"
	return ""


func a_third_house_for_both() -> String:
	var v := _empty_village()
	var w: World = v[0]
	var area: Rect2i = v[1]
	var a := _person(w)
	var b := _person(w)
	_partners(w, a, b)
	var c1 := _person(w)
	var c2 := _person(w)
	_partners(w, c1, c2)
	var c3 := _person(w)
	var c4 := _person(w)
	_partners(w, c3, c4)
	var t1 := _person(w)
	var t2 := _person(w)
	t1.ai["trader"] = 1
	t2.ai["trader"] = 1
	for x in [a, c3, c4, t1]:
		_put(w, area, v[2], x)
	for x in [b, c1, c2, t2]:
		_put(w, area, v[3], x)
	for s in v[4]:
		_fill(w, area, s, 0)
	var third = v[4][-1]
	var leave := []
	for o in Places.members(w, PLACE):   # two beds freed in the last house
		if o.bed != null and is_same(_in(w, o.bed), third) and leave.size() < 2:
			leave.append(o)
	for o in leave:
		_send_off(w, o)
	_turn(w, area)
	if not is_same(_in(w, a.bed), third) or not is_same(_in(w, b.bed), third):
		return "not both into the third house: %s, %s" % [a.bed, b.bed]
	var ev := _said(w, "moved_beds")
	if ev.size() != 1:
		return "one moved_beds: %d" % ev.size()
	print("  " + EventText.sentence(ev[0], w, defs))
	return ""


## The rule free_bed kept until 0.74, for comparing.
func _old_free_bed(w: World, home: Rect2i) -> Vector2i:
	var taken: Dictionary = Places.roster(w).taken
	for dw in Places._dwellings(w, defs, home):
		var s: Dictionary = dw[0]
		var fp: Array = dw[2]
		var beds := 0
		for dy in fp[1]:
			for dx in fp[0]:
				if taken.has(Vector2i(s.pos[0] + dx, s.pos[1] + dy)):
					beds += 1
		if beds >= int(dw[1]):
			continue
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
				if not taken.has(p):
					return p
	return Vector2i(-1, -1)


func _same_as_ever(w: World) -> String:
	for p in w.map.places:
		var area := Places.area(w, String(p.id))
		if Places.free_bed(w, defs, area) != _old_free_bed(w, area):
			return "%s: %s, was %s" % [p.id, Places.free_bed(w, defs, area), _old_free_bed(w, area)]
	return ""


func asked_with_no_one_it_is_as_it_was() -> String:
	for sd in [7, 19, 31]:
		var msg := _same_as_ever(_world(sd))
		if msg != "":
			return "seed %d: %s" % [sd, msg]
	var s := _setup()
	if s.is_empty():
		return "(the check needs three dwellings with room at %s)" % PLACE
	var msg := _same_as_ever(s[0])
	if msg != "":
		return "a couple apart: " + msg
	if playtest != "":
		var w = _load()
		if w is String:
			return w
		msg = _same_as_ever(w)
		if msg != "":
			return "the player's world: " + msg
	return ""


func _load():
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read %s" % playtest
	var d := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if d.world == null:
		return str(d.error)
	var w: World = d.world
	w._defs = defs
	Places.grow_areas(w, defs)
	return w


## The player's world: the player and their partner sleep in two dwellings at home, both full; the
## day's turn brings them under one roof (a swap: someone single in the partner's house takes the
## player's old bed).
func on_the_playtest_world() -> String:
	if playtest == "":
		return ""   # (no world given)
	var w = _load()
	if w is String:
		return w
	var pc = w.pc_entity()
	var mate = Fellowship.partner_of(w, pc)
	if mate == null or pc.bed == null or mate.bed == null:
		return "(the world: the player and a partner, both with beds: %s)" % [mate]
	var home := Places.home_id(w, pc)
	var area := Places.area(w, home)
	print("  the player's bed %s (%s), their partner's %s (%s); at home %d dwellings with room" % [pc.bed, w.dwelling_at(pc.bed).type, mate.bed, w.dwelling_at(mate.bed).type, _rooms(w, area).size()])
	if is_same(w.dwelling_at(pc.bed), w.dwelling_at(mate.bed)):
		return "(the world: they sleep under one roof already)"
	_note_shared(w, home)
	var n: int = w.events.size()
	Places.settle_beds(w, defs, Places.members(w, home).duplicate(), area)
	for ev in w.events.slice(n):
		print("  " + EventText.sentence(ev, w, defs))
	print("  after the day's turn: %s, %s" % [pc.bed, mate.bed])
	if not is_same(w.dwelling_at(pc.bed), w.dwelling_at(mate.bed)):
		return "still apart after the day's turn"
	return _couples_kept(w, home, [pc.id, mate.id])


## Every couple at `home` that shared a dwelling before still does (`skip`: the couple just joined).
func _couples_kept(w, home: String, skip: Array) -> String:
	for o in Places.members(w, home):
		var q = Fellowship.partner_of(w, o)
		if q == null or o.bed == null or q.bed == null or o.id in skip:
			continue
		if not is_same(w.dwelling_at(o.bed), w.dwelling_at(q.bed)) and _shared.has(o.id):
			return "%s and %s split" % [o.name, q.name]
	return ""


## Ids of those sleeping beside their partner (`_note_shared` before the turn).
var _shared := {}

func _note_shared(w, home: String) -> void:
	_shared = {}
	for o in Places.members(w, home):
		var q = Fellowship.partner_of(w, o)
		if q != null and o.bed != null and q.bed != null and is_same(w.dwelling_at(o.bed), w.dwelling_at(q.bed)):
			_shared[o.id] = true
