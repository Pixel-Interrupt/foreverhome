extends SceneTree
## 0.83.2 playtest fixes (sim/systems/orders.gd's camp beds, sally.gd's help in the band, requests.gd,
## raids.gd's raids seen off, commands.gd's band packs, combat.gd's Defensive): one of the band sleeps
## in a free bed of the camp (a lean-to nobody's, a band-mate's tent), never the leader's or the
## player's own tent nor a household's hut, as a night's claim (their `bed` untouched), under the roof's
## warmth; one of the band is asked for a hand ("Help me with ..."), not to join again, and gives it
## while camped; a camp's fire-maker with a full pack doesn't walk to the woods and back for ever; a
## raider killed near the village raided is a raid foiled, and the village thanks whoever did it
## (capped a raid; a plain fight, or far off, nothing); the band eats from one another's packs and
## passes things between them (never what is worn or held); Defensive strikes a foe within its weapon's
## reach without moving, and goes to a friend's help within 6 tiles (not at 9); one of your own village
## out raiding elsewhere is no foe of yours. With the designer's two world pulls (skipped cleanly when
## absent): Brida beds down in the empty lean-to (pull-1), may be asked for a hand, and
## gathers at the camp in Lindenthorpe instead of walking in and out of it (pull-2).
## tests/test_camp0832.py runs it.
##   godot --headless --path game --script res://tools/check_camp0832.gd -- [--only name] [--pulls <dir>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Orders := preload("res://sim/systems/orders.gd")
const Tents := preload("res://sim/systems/tents.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Social := preload("res://sim/systems/social.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Building := preload("res://sim/systems/building.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const PULL_BEDS := "pull-1"
const PULL_LOOP := "pull-2"
const PULL_DROGO := "pull-3"

var defs: Defs
var pulls := ""


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	pulls = String(args.get("pulls", ""))
	var failed := 0
	var names := ["camp_beds_for_the_band", "free_time_beds_and_doors", "help_from_one_of_the_band", "a_full_pack_stays_at_camp",
			"raiders_seen_off_are_thanked", "band_packs_are_shared", "defensive_strikes_what_it_reaches", "defensive_helps_a_friend",
			"own_village_raider_is_no_foe", "the_playtest_beds", "the_playtest_loop", "the_playtest_drogo"]
	if args.has("only"):
		names = [String(args.only)]
	for name in names:
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "a script error (see above)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers (check_orders079's) ---------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	Far.ensure(w, defs)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _well(e, rest := true) -> void:
	if e == null or not e.alive:
		return
	for id in defs.ids("needs"):
		if id != "rest" or rest:
			e.needs[id] = 100.0
	e.health = 100.0


func _run_min(w: World, minutes: int, fed := [], until := Callable()) -> bool:
	var pc := w.pc_entity()
	for i in minutes:
		Sim.run(w, defs, 60)
		if pc.action == null or pc.action.type != "sleep":
			_well(pc)
		pc.hp = pc.hp_max
		for e in fed:
			if e.alive:
				for n in ["food", "water", "warmth"]:
					if e.needs.has(n):
						e.needs[n] = maxf(float(e.needs[n]), 80.0)
		if until.is_valid() and until.call():
			return true
	return false


func _to_hour(w: World, hour: int, fed := []) -> void:
	var guard := 0
	while Clock.hour(w.time) != hour and guard < 30:
		Sim.run(w, defs, Clock.HOUR - w.time % Clock.HOUR)
		_well(w.pc_entity())
		for e in fed:
			_well(e)
		guard += 1


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind and int(ev.t) >= since)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _person(w: World, name: String, place: String, regard := 60.0) -> Variant:
	var e = Chronicle._new_adult(w, defs, name, w.time - 28 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = ["bold", "steady"]
	e.skills["hunting"] = 5.0
	Social.shift(w, e.id, w.pc, regard - Social.opinion(w, e.id, w.pc))
	e.ai["offered_at"] = 1 << 40
	return e


func _camp_ground(w: World, from: Vector2i, away := 25) -> Vector2i:
	var harea: Rect2i = Places.area(w, "homestead")
	for r in range(away, away + 60):
		for d in [Vector2i(0, r), Vector2i(r, 0), Vector2i(0, -r), Vector2i(-r, 0), Vector2i(r, r), Vector2i(-r, r)]:
			var c: Vector2i = from + d
			if not w.map.in_bounds(c) or not w.map.walkable(c) or harea.grow(4).has_point(c):
				continue
			var ok := 0
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					if Tents.ground_refusal(w, defs, c + Vector2i(dx, dy)) == "":
						ok += 1
			if ok >= 45:
				return c
	return Vector2i(-1, -1)


func _place_at(w: World, at: Vector2i, people: Array) -> void:
	for e in people:
		var spot: Vector2i = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at)
		e.pos = spot if spot.x >= 0 else at
		e.action = null
		e.combat = {}
		if e.tier == 3:
			e.tier = 2
	Tiers.update(w, defs)
	for e in people:
		if e.tier != 1 and e.id != w.pc:
			Tiers.promote(w, defs, e)
		e.pos = Places.free_beside(w, Rect2i(at, Vector2i.ONE), at) if e.id != w.pc else e.pos
		e.action = null


## The player out on a patrol with `names` (tents or none, firewood, food, water), on open ground. [w, band, at]
func _out(names: Array, tents := true, food := 6, hour := 16) -> Array:
	var w := _world()
	var pc := w.pc_entity()
	var band := []
	for n in names:
		var e = _person(w, n, "homestead")
		if tents:
			_give(w, e.inventory, "tent", 1)
		_give(w, e.inventory, "firewood", 3)
		if food > 0:
			_give(w, e.inventory, "dried_meat", food)
		_give(w, e.inventory, "water", 4)
		band.append(e)
	_go(w, {"type": "trip_set", "k": "patrol", "to": "home"})
	_place_at(w, pc.pos, band)
	for e in band:
		_go(w, {"type": "ask_join", "of": e.id})
	_to_hour(w, hour, band)
	for e in band:
		for st in e.inventory.duplicate():
			if not String(st.item) in ["tent", "firewood", "dried_meat", "water", "peasant_clothes", "spear"]:
				w.ledger_change(String(st.item), -int(st.qty))
				e.inventory.erase(st)
	var at := _camp_ground(w, pc.pos)
	pc.pos = at
	_place_at(w, at, band)
	var err := _go(w, {"type": "set_out"})
	if err != "":
		push_error("set out: " + err)
	return [w, band, at]


## A structure of `type` put up on the nearest free open ground to `near` (a tent pitched by `by`).
func _put(w: World, type: String, near: Vector2i, by := -1) -> Dictionary:
	var fp: Array = defs.get_def("structures", type).footprint
	for r in range(1, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := near + Vector2i(dx, dy)
				var ok := true
				for yy in int(fp[1]):
					for xx in int(fp[0]):
						var q := p + Vector2i(xx, yy)
						if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or Tents.ground_refusal(w, defs, q) != "":
							ok = false
						for o in w.living_people():
							if o.pos == q:
								ok = false
				if not ok:
					continue
				var s := w.add_structure(defs, type, p)
				if by >= 0:
					s["pitched_by"] = by
					s["pitched"] = w.time
				w.index_structures(defs)
				return s
	return {}


func _inside(s: Dictionary, p) -> bool:
	return p != null and Doors.rect(defs, s).has_point(p)


func _asleep(e) -> bool:
	return e.action != null and String(e.action.type) == "sleep"


## The designer's pulled world from `name` (a folder with world.json, atlas.json, maps/), or null.
func _pull(name: String):
	var dirs := []
	if pulls != "":
		dirs.append(pulls.path_join(name))
	var here := ProjectSettings.globalize_path("res://").path_join("..")
	for up in ["", "..", "../..", "../../..", "../../../.."]:
		dirs.append(here.path_join(up).path_join("build/logs/phone").path_join(name))
	for d in dirs:
		if FileAccess.file_exists(String(d).path_join("world.json")):
			# (a copy in user://, so nothing is ever written beside the designer's files)
			var to := "user://camp0832/" + name
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(to).path_join("maps"))
			for f in ["world.json", "atlas.json"]:
				if FileAccess.file_exists(String(d).path_join(f)):
					DirAccess.copy_absolute(String(d).path_join(f), ProjectSettings.globalize_path(to).path_join(f))
			var md := DirAccess.open(String(d).path_join("maps"))
			if md != null:
				for f in md.get_files():
					DirAccess.copy_absolute(String(d).path_join("maps").path_join(f), ProjectSettings.globalize_path(to).path_join("maps").path_join(f))
			var r: Dictionary = Store.new(to).load_world(defs)
			if r.world == null:
				push_error("can't load %s: %s" % [name, r.fatal])
				return null
			r.world._defs = defs
			return r.world
	return null


# --- 1. camp beds ------------------------------------------------------------------------------------

## Make camp, no tents in the band: each sleeps in the lean-to (nobody's), never the player's tent nor a
## household's hut; a night's claim, `bed` as it was; the roof's warmth theirs.
func camp_beds_for_the_band() -> String:
	var r := _out(["Ada", "Bram", "Cora"], false)
	var w: World = r[0]
	var band: Array = r[1]
	var at: Vector2i = r[2]
	var pc := w.pc_entity()
	var mine := _put(w, "tent", at + Vector2i(1, 0), pc.id)
	var lean := _put(w, "lean_to", at + Vector2i(-3, -3))
	if mine.is_empty() or lean.is_empty():
		return "no ground for the tent and the lean-to"
	var beds := {}
	for e in band:
		beds[e.id] = e.bed
	if _go(w, {"type": "order", "o": "camp"}) != "":
		return "camp refused"
	_to_hour(w, 21, band)
	for e in band:
		e.needs["rest"] = 30.0
	# (one keeps the camp's watch by turns: the rest sleep)
	var off_watch := func(): return band.filter(func(e): return String(e.ai.get("goal", "")) != "camp_watch")
	var slept := func(): return not off_watch.call().is_empty() and off_watch.call().all(func(e): return _asleep(e))
	if not _run_min(w, 120, band, slept):
		return "not asleep by 23:00: %s" % [band.map(func(e): return [e.name, e.pos, e.action, e.ai.get("goal")])]
	var sleepers: Array = off_watch.call()
	for e in sleepers:
		if _inside(mine, e.pos):
			return "%s took the player's tent" % e.name
		if not _inside(lean, e.pos):
			return "%s sleeps at %s, not in the lean-to at %s" % [e.name, e.pos, lean.pos]
		if e.bed != beds[e.id]:
			return "%s's bed changed: %s" % [e.name, e.bed]
		var cb = e.ai.get("camp_bed")
		if not (cb is Array and _inside(lean, Vector2i(int(cb[0]), int(cb[1])))):
			return "%s has no claim on the lean-to: %s" % [e.name, cb]
		if Needs._property_here(w, defs, e, "insulation") <= 0.0:
			return "%s gets no roof's warmth" % e.name
	if sleepers.size() > 1 and sleepers[0].pos == sleepers[1].pos:
		return "two on one tile of the lean-to"
	return _problems(w)


## Free time at night: one of the band sleeps in a band-mate's tent (pitched, its pitcher on watch
## elsewhere) or the lean-to; a household's hut stays shut; the door says why it is open.
func free_time_beds_and_doors() -> String:
	var r := _out(["Ada", "Bram", "Cora"], false)
	var w: World = r[0]
	var band: Array = r[1]
	var at: Vector2i = r[2]
	var ada = band[0]
	var bram = band[1]
	var cora = band[2]
	# Ada's tent stands; Ada herself is to sleep by the fire: Bram may take it, but not the leader's
	var hers := _put(w, "tent", at + Vector2i(2, 0), ada.id)
	var pcs := _put(w, "tent", at + Vector2i(-2, 0), w.pc)
	if hers.is_empty() or pcs.is_empty():
		return "no ground for the tents"
	# a stranger (of no band) can't use the door of Ada's tent; Bram, of her band, can
	var stranger = _person(w, "Ulf", _other_places(w)[0])
	if not Doors.is_shut(w, defs, hers, stranger) and Tents.household(w, hers) != "":
		return "a stranger may walk into Ada's tent"
	if _go(w, {"type": "order", "o": "free"}) != "":
		return "free time refused"
	_to_hour(w, 22, band)
	ada.ai["camp_bed"] = [at.x + 40, at.y + 40, w.time + Clock.DAY]   # (Ada's claim is elsewhere tonight)
	for e in [bram, cora]:
		e.needs["rest"] = 30.0
	ada.needs["rest"] = 100.0
	if not _run_min(w, 120, band, func(): return _asleep(bram) and _asleep(cora)):
		return "not asleep: %s" % [[bram, cora].map(func(e): return [e.name, e.pos, e.action, e.ai.get("goal")])]
	var in_hers := [bram, cora].filter(func(e): return _inside(hers, e.pos))
	if in_hers.size() != 1:
		return "Ada's tent (one bed) holds %d of them" % in_hers.size()
	for e in [bram, cora]:
		if _inside(pcs, e.pos):
			return "%s took the leader's tent" % e.name
	var other = cora if in_hers[0] == bram else bram
	if _inside(hers, other.pos):
		return "two in one tent"
	if String(Doors.door(w, defs, hers, in_hers[0]).why) not in ["band", "home"]:
		return "the door to Ada's tent for %s: %s" % [in_hers[0].name, Doors.door(w, defs, hers, in_hers[0]).why]
	return _problems(w)


# --- 2. help from one of the band -------------------------------------------------------------------

func _help_row(w: World, pc, e) -> Array:
	for o in Requests.options(w, defs, pc, e):
		if String(o[0]) == "help":
			return o
	return []


## One already of the band is asked for a hand with the plan (not to join again); they give it while
## camped, then go back to the camp. One not of the band is still asked to join it.
func help_from_one_of_the_band() -> String:
	var r := _out(["Ada"], true, 6, 10)
	var w: World = r[0]
	var ada = r[1][0]
	var at: Vector2i = r[2]
	var pc := w.pc_entity()
	Social.shift(w, ada.id, pc.id, 100.0)
	if _go(w, {"type": "order", "o": "camp"}) != "":
		return "camp refused"
	_run_min(w, 40, [ada])
	var spot := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		if Building.place(w, defs, "drying_rack", pc.pos + d, pc.id) == "":
			spot = pc.pos + d
			break
	if spot.x < 0:
		return "no room for the drying rack"
	var rack = Building.plan_at(w, defs, spot)
	_give(w, pc.inventory, "poles", 4)
	_give(w, pc.inventory, "thatch", 2)
	Building.deliver(w, defs, pc, rack)   # (all there: labour is what's left)
	ada.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	ada.action = null
	var row := _help_row(w, pc, ada)
	if row.is_empty() or not String(row[1]).begins_with("Help me with the") or String(row[1]).contains("band"):
		return "the row for one of the band: %s" % [row]
	var said := ""
	for i in 6:
		said = Requests.ask(w, defs, pc, ada, "help")
		if ada.ai.has("commit"):
			break
	if not ada.ai.has("commit"):
		return "Ada didn't agree: %s" % said
	var pid := int(ada.ai.commit.get("plan", -1))   # (the rack, or the camp's own fire still a plan)
	var labour := func():
		for st in w.plans:
			if int(st.id) == pid:
				return float(st.get("labour", 0.0))
		return 1.0e9
	var l0: float = labour.call()
	var building := func(): return ada.action != null and String(ada.action.type) == "build" and String(ada.ai.get("goal", "")) == "help"
	if not _run_min(w, 60, [ada], func(): return building.call() and labour.call() > l0):
		return "Ada did nothing for the plan: %s goal %s at %s" % [ada.action, ada.ai.get("goal"), ada.pos]
	if Orders.leader_for(w, ada) != pc:
		return "Ada left the band to help"
	# a stranger of the homestead, not in the band: still asked to join it
	var bo = _person(w, "Bo", "homestead")
	bo.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	Tiers.promote(w, defs, bo)
	var row2 := _help_row(w, pc, bo)
	if row2.is_empty() or not String(row2[1]).contains("join my band"):
		return "the row for one not of the band: %s" % [row2]
	# the promise kept or lapsed: Ada back at the camp's order
	ada.ai.commit["until"] = w.time   # (its hours up)
	_run_min(w, 10, [ada])
	if not String(ada.ai.get("goal", "")).begins_with("camp") or Orders.leader_for(w, ada) != pc:
		return "Ada not back at the camp's order: goal %s" % ada.ai.get("goal")
	return _problems(w)


# --- 3. the loop ------------------------------------------------------------------------------------

## The camp's fire-maker with a pack too full for a round of firewood, no wood among the band, by day:
## stays about the camp (0.83.2: walked to the woods and back every four minutes).
func a_full_pack_stays_at_camp() -> String:
	var r := _out(["Ada"], false, 6, 10)
	var w: World = r[0]
	var ada = r[1][0]
	var at: Vector2i = r[2]
	for st in ada.inventory.duplicate():
		if String(st.item) == "firewood":
			w.ledger_change("firewood", -int(st.qty))
			ada.inventory.erase(st)
	var room := Inventory.room_for(defs, ada, "barley")
	_give(w, ada.inventory, "barley", room)
	if _go(w, {"type": "order", "o": "camp"}) != "":
		return "camp refused"
	var far := 0
	var walks := 0
	for i in 120:
		_run_min(w, 1, [ada])
		if Combat.dist(ada.pos, at) > Orders.CAMP_NEAR + 2:
			far += 1
		if String(ada.ai.get("goal", "")) == "camp" and ada.action != null and String(ada.action.type) == "walk" and Combat.dist(Vector2i(ada.action.path[-1][0], ada.action.path[-1][1]) if not ada.action.path.is_empty() else ada.pos, at) > Orders.FORAGE_REACH / 2:
			walks += 1
	if far > 20:
		return "Ada was off from the camp %d minutes of 120 (at %s)" % [far, ada.pos]
	return _problems(w)


# --- 4. raids seen off ------------------------------------------------------------------------------

func _other_places(w: World) -> Array:
	var out := []
	for p in w.place_ids:
		if String(p) != "homestead" and not Places.members(w, String(p)).is_empty():
			out.append(String(p))
	out.sort()
	return out


func _store_of(w: World, place: String):
	var area: Rect2i = Places.area(w, place)
	for s in w.structures:
		if s.has("storage") and Places.is_store(defs, s) and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			return s
	return null


## A raider set out on a village, killed by the player near it: raid_foiled [raider, player], each of
## the village thinks better of the player (8, 4 for the next, at most 15 a raid); Repute's band_breaker
## reads it. A plain fight, and a raider far off, are nothing.
func raiders_seen_off_are_thanked() -> String:
	var w := _world()
	Sim.run(w, defs, 600)
	var pc := w.pc_entity()
	var places := _other_places(w)
	if places.size() < 2:
		return "too few villages"
	var p: String = places[0]
	var from: String = places[1]
	var store = _store_of(w, p)
	if store == null:
		return "%s has no store" % p
	var area: Rect2i = Places.area(w, p)
	var folk: Array = Places.members(w, p)
	var before := {}
	for m in folk:
		before[m.id] = Social.opinion(w, m.id, pc.id)
	var raiders := []
	for i in 4:
		var e = _person(w, "Rook%d" % i, from, 0.0)
		e.pos = Places.free_beside(w, Rect2i(area.position + Vector2i(-2, area.size.y / 2), Vector2i.ONE), area.position)
		Raids.start(w, defs, e, {"place": p, "store": store})
		if not e.ai.has("raid"):
			return "the raid didn't start"
		raiders.append(e)
	pc.pos = Places.free_beside(w, Rect2i(raiders[0].pos, Vector2i.ONE), raiders[0].pos)
	Combat._kill(w, defs, pc, raiders[0])
	var ev := _events(w, "raid_foiled").filter(func(x): return x.who.size() > 1 and int(x.who[0]) == raiders[0].id)
	if ev.size() != 1 or int(ev[0].who[1]) != pc.id or String(ev[0].data.place) != p:
		return "no raid_foiled for the first: %s" % [ev]
	for m in folk:
		var up: float = Social.opinion(w, m.id, pc.id) - float(before[m.id])
		if up < Raids.THANKS_FIRST - 0.01:
			return "%s thinks only %.1f better of the player" % [m.name, up]
	Combat._kill(w, defs, pc, raiders[1])
	Combat._kill(w, defs, pc, raiders[2])
	for m in folk:
		var up: float = Social.opinion(w, m.id, pc.id) - float(before[m.id])
		if up > Raids.THANKS_CAP + Raids.THANKS_SAW + 0.01 or up < Raids.THANKS_CAP - 0.01:
			return "%s, three raiders seen off: %.1f (the cap is %.0f, +%.0f for a watcher)" % [m.name, up, Raids.THANKS_CAP, Raids.THANKS_SAW]
	if not Repute.from_event(w, defs, ev[0]):
		return "Repute didn't take the raid_foiled"
	# a raider far off (sixty tiles from the village and the spot): nothing
	var far = raiders[3]
	var fp := Vector2i(clampi(area.position.x - 60, 2, w.map.width - 3), clampi(area.position.y, 2, w.map.height - 3))
	if Combat.dist(fp, area.position) < 40:
		fp = Vector2i(clampi(area.end.x + 60, 2, w.map.width - 3), fp.y)
	far.pos = fp
	var n0 := _events(w, "raid_foiled").size()
	Combat._kill(w, defs, pc, far)
	if Combat.dist(fp, area.position) > Raids.FOIL_REACH + 2 and _events(w, "raid_foiled").size() != n0:
		return "a raider far off counted as a raid foiled"
	# a plain fight (no raid): nothing
	var plain = _person(w, "Brawn", from, 0.0)
	plain.pos = Places.free_beside(w, Rect2i(area.position, Vector2i.ONE), area.position)
	var o0 := Social.opinion(w, folk[0].id, pc.id)
	Combat._kill(w, defs, pc, plain)
	if _events(w, "raid_foiled").size() != n0 or Social.opinion(w, folk[0].id, pc.id) != o0:
		return "a plain fight was thanked"
	# an NPC defender (parity): one of the third village sees off a fresh raider
	var npc = _person(w, "Hild", places[2] if places.size() > 2 else from, 0.0)
	var fresh = _person(w, "Rook9", from, 0.0)
	fresh.pos = Places.free_beside(w, Rect2i(area.position, Vector2i.ONE), area.position)
	Raids.start(w, defs, fresh, {"place": p, "store": store})
	npc.pos = Places.free_beside(w, Rect2i(fresh.pos, Vector2i.ONE), fresh.pos)
	var h0 := Social.opinion(w, folk[0].id, npc.id)
	Combat._kill(w, defs, npc, fresh)
	if places.size() > 2 and Social.opinion(w, folk[0].id, npc.id) - h0 < Raids.THANKS_FIRST - 0.01:
		return "an NPC who saw a raider off wasn't thanked"
	return _problems(w)


# --- 5. the band's packs ----------------------------------------------------------------------------

## Beside one of the band, Eat takes from their pack once yours has nothing (the event names them);
## they eat from yours the same; take and give between packs, never what is worn or held; nobody else's.
func band_packs_are_shared() -> String:
	var r := _out(["Ada"], true, 6, 10)
	var w: World = r[0]
	var ada = r[1][0]
	var pc := w.pc_entity()
	for st in pc.inventory.duplicate():
		if Places.food_value(defs, String(st.item), "nutrition") > 0.0:
			w.ledger_change(String(st.item), -int(st.qty))
			pc.inventory.erase(st)
	ada.pos = pc.pos
	pc.needs["food"] = 40.0
	_give(w, ada.inventory, "dried_meat", 4)
	var had := Inventory.count(ada.inventory, "dried_meat")
	var why := _go(w, {"type": "satisfy", "need": "food"})
	if why != "":
		return "Eat beside Ada: %s" % why
	var ev = w.events[-1]
	if ev.kind != "satisfied" or int(ev.data.get("mate", -1)) != ada.id or not ev.data.has("from_mate"):
		return "the meal doesn't say whose: %s" % [ev]
	if Inventory.count(ada.inventory, "dried_meat") >= had:
		return "Ada's food untouched"
	# Ada eats from the player's pack (parity), hers empty
	for st in ada.inventory.duplicate():
		if Places.food_value(defs, String(st.item), "nutrition") > 0.0:
			w.ledger_change(String(st.item), -int(st.qty))
			ada.inventory.erase(st)
	_give(w, pc.inventory, "dried_meat", 3)
	ada.needs["food"] = 40.0
	if _go(w, {"type": "satisfy", "need": "food", "who": ada.id, "ai": true}) != "" or Inventory.count(pc.inventory, "dried_meat") >= 3:
		return "Ada couldn't eat from the player's pack"
	# take and give
	if _go(w, {"type": "band_take", "item": "water", "qty": 2, "mate": ada.id}) != "":
		return "take water from Ada refused"
	if _go(w, {"type": "band_give", "item": "water", "qty": 1, "mate": ada.id}) != "":
		return "give water to Ada refused"
	var worn: Dictionary = Commands.band_kept(defs, ada)
	for it in worn:
		var n := Inventory.count(ada.inventory, String(it))
		if n > 0 and n <= int(worn[it]) and _go(w, {"type": "band_take", "item": String(it), "qty": 1, "mate": ada.id}) == "":
			return "took Ada's %s, worn or in hand" % it
	# one not of the band: nothing from them
	var bo = _person(w, "Bo", "homestead")
	bo.pos = pc.pos
	_give(w, bo.inventory, "bread" if defs.has("items", "bread") else "dried_fish", 4)
	ada.pos = pc.pos + Vector2i(5, 5)
	for st in pc.inventory.duplicate():
		if Places.food_value(defs, String(st.item), "nutrition") > 0.0:
			w.ledger_change(String(st.item), -int(st.qty))
			pc.inventory.erase(st)
	pc.needs["food"] = 40.0
	if _go(w, {"type": "satisfy", "need": "food"}) == "":
		return "ate from the pack of one not of the band"
	if _go(w, {"type": "band_take", "item": "water", "qty": 1, "mate": bo.id}) == "":
		return "took from one not of the band"
	return _problems(w)


# --- 6. Defensive -----------------------------------------------------------------------------------

## A built world, the player Defensive with a bow, a raider (hostile) set at `d` tiles.
func _archer(w: World):
	var pc := w.pc_entity()
	_give(w, pc.inventory, "bow", 1)
	if defs.has("items", "arrow"):
		_give(w, pc.inventory, "arrow", 20)
	Combat.set_stance(w, defs, pc, "defensive", "ranged")
	return pc


func _open_ground(w: World, from: Vector2i) -> Vector2i:
	return _camp_ground(w, from, 30)


func _foe(w: World, name: String, at: Vector2i, from: String):
	var e = _person(w, name, from, -40.0)
	e.pos = at
	e.hostile = true
	Tiers.promote(w, defs, e)
	e.pos = at
	return e


## Defensive with a bow: a hostile five tiles off is shot at, the archer never stepping; with a spear,
## one three tiles off is left, one beside struck. A beast minding its own business is left be.
func defensive_strikes_what_it_reaches() -> String:
	var w := _world()
	var pc = _archer(w)
	var at := _open_ground(w, pc.pos)
	if at.x < 0:
		return "no open ground"
	pc.pos = at
	var reach := Combat.reach(defs, pc, "ranged")
	if reach < 5:
		return "the bow reaches only %d" % reach
	var places := _other_places(w)
	var raider = _foe(w, "Rook", at + Vector2i(5, 0), places[0])
	Combat.watch(w, defs, pc, Combat.threats(w))
	if int(pc.combat.get("target", -1)) != raider.id:
		return "the archer didn't take on the raider five off: %s" % [pc.combat]
	var stood: Vector2i = pc.pos
	raider.stance = {"intent": "defensive", "method": "melee"}
	for i in 6:
		Sim.run(w, defs, 10)
		if pc.pos != stood:
			return "the archer stepped toward the raider (%s -> %s)" % [stood, pc.pos]
	# melee: three off, nothing; beside, struck
	var w2 := _world()
	var pc2 := w2.pc_entity()
	var at2 := _open_ground(w2, pc2.pos)
	pc2.pos = at2
	Combat.set_stance(w2, defs, pc2, "defensive", "melee")
	var r2 = _foe(w2, "Rook", at2 + Vector2i(3, 0), _other_places(w2)[0])
	Combat.watch(w2, defs, pc2, Combat.threats(w2))
	if pc2.combat.has("target"):
		return "a spear took on a raider three tiles off"
	r2.pos = at2 + Vector2i(1, 0)
	Combat.watch(w2, defs, pc2, Combat.threats(w2))
	if int(pc2.combat.get("target", -1)) != r2.id:
		return "a spear didn't strike the raider beside it"
	return ""


## A friend (one of the band) set upon five tiles off: the Defensive archer goes to it; nine off, not.
func defensive_helps_a_friend() -> String:
	for d in [5, 9]:
		var r := _out(["Ada"], true, 6, 10)
		var w: World = r[0]
		var ada = r[1][0]
		var pc := w.pc_entity()
		_archer(w)
		ada.pos = pc.pos + Vector2i(d, 0)
		if not w.map.walkable(ada.pos):
			ada.pos = pc.pos + Vector2i(0, d)
		var wolfish = _person(w, "Grim", _other_places(w)[0], -60.0)
		wolfish.hostile = true
		wolfish.pos = ada.pos + Vector2i(1, 0)
		Tiers.promote(w, defs, wolfish)
		wolfish.pos = ada.pos + Vector2i(1, 0)
		Combat.engage(w, defs, wolfish, ada)
		pc.combat = {}
		Combat.watch(w, defs, pc, Combat.threats(w))
		var on_it: bool = int(pc.combat.get("target", -1)) == wolfish.id
		if d == 5 and not on_it:
			return "a friend five off set upon: the archer stood by (%s)" % [pc.combat]
		if d == 9 and on_it:
			return "a friend nine off: the archer went anyway"
	return ""


## Drogo's case: one of the player's own village out raiding another is no foe of the player's (not
## red, not struck by Defensive); the same raider is a foe to the village raided.
func own_village_raider_is_no_foe() -> String:
	var w := _world()
	var pc = _archer(w)
	var at := _open_ground(w, pc.pos)
	pc.pos = at
	var places := _other_places(w)
	var p: String = places[0]
	var store = _store_of(w, p)
	var drogo = _person(w, "Drogo", "homestead", 50.0)
	drogo.pos = at + Vector2i(4, 0)
	Tiers.promote(w, defs, drogo)
	drogo.pos = at + Vector2i(4, 0)
	Raids.start(w, defs, drogo, {"place": p, "store": store})
	drogo.hostile = true
	if Combat.hostile_to(w, pc, drogo):
		return "one of the player's own village out raiding is hostile to the player"
	Combat.watch(w, defs, pc, Combat.threats(w))
	if pc.combat.has("target"):
		return "the Defensive player shot one of their own village"
	var theirs: Array = Places.members(w, p)
	if not theirs.is_empty() and not Combat.hostile_to(w, theirs[0], drogo):
		return "the raider isn't hostile to the village raided"
	return ""


# --- the designer's pulls ---------------------------------------------------------------------------

## Day 420.93 on free time: Brida, woken tired at night, beds down in the empty lean-to 5137, not on
## the bare ground nor in the player's tent 5124; her bed untouched.
func the_playtest_beds() -> String:
	var w = _pull(PULL_BEDS)
	if w == null:
		print("  (no %s: skipped)" % PULL_BEDS)
		return ""
	var brida = w.entities.get(1129)
	var lean = null
	var tent = null
	for s in w.structures:
		if int(s.id) == 5137:
			lean = s
		if int(s.id) == 5124:
			tent = s
	if brida == null or lean == null or tent == null:
		return "the pull isn't the one expected"
	var bed = brida.bed
	brida.action = null
	brida.needs["rest"] = 40.0
	brida.ai["next_think"] = 0
	brida.ai["idle_until"] = 0
	var ok := _run_min(w, 30, [brida], func(): return _asleep(brida) and _inside(lean, brida.pos))
	if not ok:
		return "Brida at %s, %s (the lean-to at %s)" % [brida.pos, brida.action, lean.pos]
	if _inside(tent, brida.pos) or brida.bed != bed:
		return "Brida took the player's tent, or a bed of her own"
	# and asked for a hand there: "Help me with ...", not "join my band"
	var pc = w.pc_entity()
	brida.action = null
	brida.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	var placed := false
	for d in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, -1)]:
		if Building.place(w, defs, "drying_rack", pc.pos + d, pc.id) == "":
			placed = true
			break
	if not placed:
		return "no room for a plan beside the player"
	var row := _help_row(w, pc, brida)
	if row.is_empty() or String(row[1]).contains("join my band") or not String(row[1]).begins_with("Help me with"):
		return "the row for Brida: %s" % [row]
	return ""


## Day 419.57: the band camped in Lindenthorpe; Brida (the fire-maker, a pack full of barley) walked in
## and out of the village every four minutes. Now she gathers at the camp and stays.
func the_playtest_loop() -> String:
	var w = _pull(PULL_LOOP)
	if w == null:
		print("  (no %s: skipped)" % PULL_LOOP)
		return ""
	var brida = w.entities.get(1129)
	var pc = w.pc_entity()
	if brida == null or String(Orders.of(pc).get("o", "")) != "camp":
		return "the pull isn't the one expected"
	var t0: int = w.time
	_run_min(w, 60, [brida])
	var crossings := _events(w, "entered_place", t0).filter(func(ev): return ev.who.has(1129)).size() \
			+ _events(w, "left_place", t0).filter(func(ev): return ev.who.has(1129)).size()
	if crossings > 2:
		return "Brida crossed Lindenthorpe's edge %d times in an hour" % crossings
	var at := Orders.spot(Orders.of(pc))
	if Combat.dist(brida.pos, at) > Orders.CAMP_NEAR + 2:
		return "Brida at %s, the camp at %s" % [brida.pos, at]
	return ""


## Day 421: Drogo of the homestead out raiding Lindenthorpe, five tiles from the player (homeless, out on
## the road with the band: the line's village is the homestead), was drawn red, and nobody's foe should
## he be: not hostile to her, and Defensive leaves him be; to Lindenthorpe's people he is.
func the_playtest_drogo() -> String:
	var w = _pull(PULL_DROGO)
	if w == null:
		print("  (no %s: skipped)" % PULL_DROGO)
		return ""
	var pc = w.pc_entity()
	var drogo = w.entities.get(4721)
	if drogo == null or not drogo.ai.has("raid"):
		return "the pull isn't the one expected"
	if Combat.hostile_to(w, pc, drogo):
		return "Drogo, of the player's own village out raiding, is hostile to the player"
	pc.combat = {}
	Combat.set_stance(w, defs, pc, "defensive", String(pc.stance.get("method", "ranged")))
	Combat.watch(w, defs, pc, Combat.threats(w))
	if int(pc.combat.get("target", -1)) == drogo.id:
		return "the Defensive player went for Drogo"
	var theirs: Array = Places.members(w, String(drogo.ai.raid.place))
	if not theirs.is_empty() and not Combat.hostile_to(w, theirs[0], drogo):
		return "Drogo isn't hostile to Lindenthorpe"
	return ""
