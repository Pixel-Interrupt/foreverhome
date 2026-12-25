extends SceneTree
## 0.85: more than one partner (the designer: "multiple partners: very rare, by personality; the
## player is free; no jealousy"). An open heart (curious and caring) may take a second partner,
## one such household a village; the player has no bar; those they have think no less of them;
## children, the household, the exodus, deaths and the family sheet take more than one; a save
## round-trips and an old one loads as it was.
## tests/test_partners085.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Children := preload("res://sim/systems/children.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Kin := preload("res://sim/systems/kin.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const LifeStory := preload("res://view/life_story.gd")

var defs: Defs
var place := ""   # the biggest village of the world in hand
var other := ""   # the next biggest


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["an_open_heart", "an_open_villager_takes_a_second", "others_never_do", "one_household_a_village",
			"the_player_is_free", "no_jealousy", "children_of_each", "the_household_goes_together",
			"a_death_and_the_story", "saved_and_loaded", "rare_in_new_worlds"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made"})
	w.checks = true
	w._defs = defs
	var sizes := []
	for pid in w.place_ids:
		if pid != "homestead" and pid != "hermitage":
			sizes.append([_folk(w, pid).size(), String(pid)])
	sizes.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	place = sizes[0][1]
	other = sizes[1][1]
	return w


func _folk(w: World, place: String) -> Array:
	return Places.members(w, place).filter(func(e): return e.kind == "person" and e.alive and e.id != w.pc and not e.ai.has("trader"))


func _clear_partners(w: World) -> void:
	for b in w.bonds.duplicate():
		if b.type == "partner":
			w.bonds.erase(b)
	w.touch_bonds()


func _open(e) -> void:
	e.ai["traits"] = ["curious", "caring"]


func _closed(e) -> void:
	e.ai["traits"] = ["bold", "steady"]


func _warm(w: World, a, b, v := 90.0) -> void:
	w.opinions[Vector2i(a.id, b.id)] = v
	w.opinions[Vector2i(b.id, a.id)] = v
	if Social.bonds_between(w, a.id, b.id, "friend").is_empty():
		Social.form(w, "friend", a.id, b.id)


func _age(w: World, e, years: float) -> void:
	e.born = w.time - int(years * float(preload("res://sim/core/clock.gd").year_seconds(defs.config.calendar)))


## Three grown folk of one village, everyone else's partners cleared: [a, b, c].
func _three(w: World) -> Array:
	_clear_partners(w)
	var f := _folk(w, place)
	if f.size() < 3:
		return []
	var out := f.slice(0, 3)
	for e in out:
		_age(w, e, 30.0)
		_closed(e)
	for e in f.slice(3):
		_closed(e)
	return out


## Fellowship's pairing, run until something forms or `days` pass.
func _pairing(w: World, days := 400) -> void:
	for i in days:
		Fellowship._scale = 1.0
		Fellowship._friendships(w, defs, w.living_people().filter(func(e): return e.kind == "person"))


func _partners(w: World, e) -> Array:
	return Fellowship.partners_of(w, e).map(func(o): return o.name)


# --- scenarios ------------------------------------------------------------------------------

func an_open_heart() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var a = t[0]
	if Fellowship.open_hearted(w, defs, a):
		return "bold and steady read as an open heart"
	_open(a)
	if not Fellowship.open_hearted(w, defs, a):
		return "curious and caring didn't"
	a.ai["traits"] = ["curious", "bold"]
	if Fellowship.open_hearted(w, defs, a):
		return "curious alone did"
	if not Fellowship.open_hearted(w, defs, w.pc_entity()):
		return "the player should always be"
	return ""


func an_open_villager_takes_a_second() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var a = t[0]
	var b = t[1]
	var c = t[2]
	_open(a)
	Social.form(w, "partner", a.id, b.id)
	_warm(w, a, c)
	_pairing(w)
	if Social.bonds_between(w, a.id, c.id, "partner").is_empty():
		return "%s (open, partnered with %s) never took %s at 90 both ways in 400 days" % [a.name, b.name, c.name]
	if Fellowship.partners_of(w, a).size() != 2 or Social.bonds_between(w, a.id, b.id, "partner").is_empty():
		return "partners of %s: %s" % [a.name, _partners(w, a)]
	# a third? more_most is 2
	var d = _folk(w, place)[3] if _folk(w, place).size() > 3 else null
	if d != null:
		_age(w, d, 30.0)
		_warm(w, a, d)
		_pairing(w, 300)
		if Fellowship.partners_of(w, a).size() > 2:
			return "a third partner: %s" % _partners(w, a)
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func others_never_do() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var a = t[0]
	var b = t[1]
	var c = t[2]
	Social.form(w, "partner", a.id, b.id)
	_warm(w, a, c)
	_pairing(w)
	if not Social.bonds_between(w, a.id, c.id, "partner").is_empty():
		return "%s (bold, steady) took a second partner" % a.name
	# c open, a not: c can't take a, who has one and no open heart
	_open(c)
	_pairing(w, 200)
	if not Social.bonds_between(w, a.id, c.id, "partner").is_empty():
		return "an open heart took someone else's only partner, who isn't open"
	return ""


func one_household_a_village() -> String:
	var w := _world()
	var f := _folk(w, place)
	if f.size() < 4:
		return "no village of four (%d)" % f.size()
	_clear_partners(w)
	for e in f:
		_age(w, e, 30.0)
		_closed(e)
	var a = f[0]
	var d = f[3]
	_open(a)
	_open(d)
	Social.form(w, "partner", a.id, f[1].id)
	Social.form(w, "partner", a.id, f[2].id)   # a lives with two already
	var far: Array = _folk(w, other)
	Social.form(w, "partner", d.id, far[0].id)   # d's partner lives elsewhere
	if Fellowship.may_take_another(w, defs, d):
		return "%s may take another though %s lives with two at the same village" % [d.name, a.name]
	if Fellowship.may_take_another(w, defs, a):
		return "%s may take a third (more_most 2)" % a.name
	if not Fellowship.may_take_another(w, defs, far[1]):
		return "someone with no partner may not"
	# the household gone (a's second let go), d may
	for bd in Social.bonds_between(w, a.id, f[2].id, "partner"):
		w.bonds.erase(bd)
	w.touch_bonds()
	if not Fellowship.may_take_another(w, defs, d):
		return "%s may not, with nobody at the village living with two" % d.name
	return ""


func the_player_is_free() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var pc = w.pc_entity()
	var a = t[0]
	var b = t[1]
	_warm(w, pc, a)
	_warm(w, pc, b)
	Social.form(w, "partner", pc.id, a.id)
	var why := Requests.partner_refusal(w, defs, pc, b)
	if why != "":
		return "the player with a partner asking a free friend: %s" % why
	Social.form(w, "partner", pc.id, b.id)
	var c = t[2]
	_warm(w, pc, c)
	if Requests.partner_refusal(w, defs, pc, c) != "":
		return "a third: %s" % Requests.partner_refusal(w, defs, pc, c)
	# someone partnered with no open heart says no
	var d = _folk(w, other)[0]
	var dp = _folk(w, other)[1]
	_closed(d)
	_warm(w, pc, d)
	Social.form(w, "partner", d.id, dp.id)
	why = Requests.partner_refusal(w, defs, pc, d)
	if not why.contains("already has a partner"):
		return "a partnered villager (not open) asked: '%s'" % why
	_open(d)
	why = Requests.partner_refusal(w, defs, pc, d)
	if why != "":
		return "a partnered open heart asked: '%s'" % why
	var opts: Array = Requests.options(w, defs, pc, c).filter(func(o): return o[0] == "partner")
	if opts.is_empty() or String(opts[0][2]) != "":
		return "the Talk row for a third: %s" % str(opts)
	return ""


func no_jealousy() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var pc = w.pc_entity()
	var a = t[0]
	var b = t[1]
	_warm(w, pc, a, 80.0)
	_warm(w, pc, b, 80.0)
	Social.form(w, "partner", pc.id, a.id)
	var mood_before := float(a.needs.get("mood", 0.0))
	var reg := float(w.opinions.get(Vector2i(a.id, pc.id), 0.0))
	b.ai.erase("asked_partner")
	b.pos = pc.pos + Vector2i(1, 0)
	b.tier = 1
	w.rng.seed = 3   # (honour's roll: Requests.answer draws)
	var said := ""
	for i in 20:
		said = String(Requests.ask(w, defs, pc, b, "partner"))
		if not Social.bonds_between(w, pc.id, b.id, "partner").is_empty():
			break
		b.ai.erase("asked_partner")
	if Social.bonds_between(w, pc.id, b.id, "partner").is_empty():
		return "never said yes: %s" % said
	if float(w.opinions.get(Vector2i(a.id, pc.id), 0.0)) < reg:
		return "%s thinks less of the player: %.1f -> %.1f" % [a.name, reg, float(w.opinions.get(Vector2i(a.id, pc.id), 0.0))]
	if float(a.needs.get("mood", 0.0)) < mood_before:
		return "%s's mood fell" % a.name
	if Fellowship.partners_of(w, pc).size() != 2:
		return "partners of the player: %s" % _partners(w, pc)
	return ""


func children_of_each() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var a = t[0]
	var b = t[1]
	var c = t[2]
	_open(a)
	Social.form(w, "partner", a.id, b.id)
	Social.form(w, "partner", a.id, c.id)
	var members := Places.members(w, place)
	if not Children.wants_room(w, defs, place, members) and Places.free_bed(w, defs, Places.area(w, place)).x < 0:
		pass   # (asked for the crash, not the answer)
	Fellowship.bear(w, defs, a, b, place)
	Fellowship.bear(w, defs, a, c, place)
	var with := {}
	for ch in Children.growing(w):
		var ps: Array = Children.parents_of(ch).map(func(x): return int(x))
		if ps.has(a.id):
			with[ps[0] if ps[0] != a.id else ps[1]] = true
	for list in [w.pending]:
		for ch in list:
			var ps: Array = ch.get("parents", []) if ch is Dictionary else []
			if ps.has(a.id):
				with[int(ps[0]) if int(ps[0]) != a.id else int(ps[1])] = true
	if not (with.has(b.id) and with.has(c.id)):
		return "a child with each: %s (want %d and %d)" % [str(with.keys()), b.id, c.id]
	for i in 60:   # the year's chances, both ways, with two partners (no crash, the ledger holds)
		w.time += 86400
		Chronicle._births(w, defs, {"id": place}, Places.members(w, place))
		Fellowship.births(w, defs)
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func the_household_goes_together() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var a = t[0]
	_open(a)
	Social.form(w, "partner", a.id, t[1].id)
	Social.form(w, "partner", a.id, t[2].id)
	var here := {}
	var free := {}
	for e in Places.members(w, place):
		here[e.id] = e
		free[e.id] = true
	var unit: Array = Exodus._unit(w, a, place, here, free)
	var ids := unit.map(func(e): return e.id)
	if not (ids.has(t[1].id) and ids.has(t[2].id)):
		return "the exodus unit of %s: %s" % [a.name, str(unit.map(func(e): return e.name))]
	return ""


func a_death_and_the_story() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var a = t[0]
	_open(a)
	Social.form(w, "partner", a.id, t[1].id)
	Social.form(w, "partner", a.id, t[2].id)
	Needs.die(w, defs, a, "wounds")
	var kin: Array = Kin.partners(w, t[1].id)
	if kin.is_empty():
		return "the family sheet of %s has no partner" % t[1].name
	var story := "\n".join(LifeStory.story(w, defs, a.id))
	if not (story.contains(t[1].name) and story.contains(t[2].name)):
		return "the life story doesn't name both: %s" % story
	if Kin.partners(w, a.id).size() != 2:
		return "Kin.partners of the dead: %s" % str(Kin.partners(w, a.id))
	# each survivor is free again
	if Fellowship.partner_count(w, t[1]) != 0:
		return "%s still counts a partner" % t[1].name
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func saved_and_loaded() -> String:
	var w := _world()
	var t := _three(w)
	if t.is_empty():
		return "no village of three"
	var pc = w.pc_entity()
	Social.form(w, "partner", pc.id, t[0].id)
	Social.form(w, "partner", pc.id, t[1].id)
	_open(t[2])
	Social.form(w, "partner", t[2].id, _folk(w, other)[0].id)
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "0.85.0"))), defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	w2._defs = defs
	var got: Array = Fellowship.partners_of(w2, w2.pc_entity()).map(func(e): return e.id)
	got.sort()
	var want := [t[0].id, t[1].id]
	want.sort()
	if got != want:
		return "the player's partners after a load: %s (want %s)" % [got, want]
	# an old save, one partner each, loads as it was (as 0.84 wrote it)
	var w3 := _world()
	var old := Codec.to_dict(w3, defs, "0.84.0")
	var r3 := Codec.from_dict(JSON.parse_string(JSON.stringify(old)), defs)
	if r3.world == null:
		return str(r3.error)
	var w4: World = r3.world
	w4._defs = defs
	for id in w3.entity_ids():
		var e = w3.entities[id]
		if e.kind != "person":
			continue
		var p1 = Fellowship.partner_of(w3, e)
		var p2 = Fellowship.partner_of(w4, w4.entities[id])
		if (p1 == null) != (p2 == null) or (p1 != null and p1.id != p2.id):
			return "%s's partner changed on load" % e.name
	return ""


## How rare: the open hearts of new worlds' villages (a made map, several seeds).
func rare_in_new_worlds() -> String:
	var villages := 0
	var open := 0
	var most := 0
	for s in [11, 23, 37]:
		var w := World.new()
		w.found(defs, s, "2026-01-01T00:00:00Z", true, {"map": "made"})
		w._defs = defs
		for pid in w.place_ids:
			if pid == "homestead" or pid == "hermitage":
				continue
			var f := _folk(w, pid)
			if f.is_empty():
				continue
			villages += 1
			var n := f.filter(func(e): return Fellowship.open_hearted(w, defs, e)).size()
			open += n
			most = maxi(most, n)
	print("    open hearts: %d in %d villages (%.2f a village, at most %d in one)" % [open, villages, float(open) / maxf(1.0, float(villages)), most])
	if villages == 0:
		return "no villages"
	if float(open) / float(villages) > 1.0:
		return "%.2f open hearts a village: not rare" % (float(open) / float(villages))
	return ""
