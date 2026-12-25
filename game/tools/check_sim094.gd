extends SceneTree
## 0.94, the designer's answers of 2026-12-18 (sim): a failed spell experiment's price wears off
## after a season; a head's death asks the player when they are next in line (the next after them
## stands in meanwhile); far lands may repeat a village kind; fishers, guards and healers have looks
## of their own on made maps; a palisade's climb weighs at least four tiles of walking; a raider
## going home is let go of a stand-off; a fight's start puts a carried handcart and the load down.
## tests/test_sim094.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Strikeout := preload("res://sim/systems/strikeout.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Rings := preload("res://sim/systems/rings.gd")
const Store := preload("res://sim/save/store.gd")
const Doors := preload("res://sim/systems/doors.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	var i := only.find("--playtest")
	if i >= 0 and i + 1 < only.size():
		playtest = only[i + 1]
		only = only.slice(0, i) + only.slice(i + 2)
	for name in ["a_failed_experiment_wears_off", "an_old_failure_wears_off_from_load", "a_death_asks_the_player",
			"letting_the_stand_in_keep_it", "far_lands_may_repeat", "fishers_guards_and_healers_look_their_own",
			"a_guard_ring_has_one_gate", "an_old_guard_village_is_rung", "a_palisade_climb_weighs_four_tiles", "a_raider_going_home_is_let_go", "the_cart_goes_down_to_fight", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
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
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _failures(e) -> Array:
	return e.modifiers.filter(func(m): return String(m.get("source", "")).begins_with("experiment:"))


# --- 1. a failed experiment -----------------------------------------------------------------------

func a_failed_experiment_wears_off() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var spell := "firebolt"
	pc.spells.erase(spell)
	pc.action = {"type": "experiment", "spell": spell}
	pc.ai["experiment"] = {"spell": spell, "since": w.time - 4 * Clock.HOUR, "until": w.time, "pct": 0}
	Magic.experiment_tick(w, defs, pc)
	var f := _failures(pc)
	if f.is_empty():
		return "no price was paid for the failure"
	var days := Magic.failed_cost_days(defs)
	for m in f:
		if int(m.get("until", -1)) != w.time + days * Clock.DAY:
			return "the price should wear off in %d days: %s" % [days, m]
	# a save keeps it
	var w2: World = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs).world
	if _failures(w2.pc_entity()).is_empty() or not _failures(w2.pc_entity())[0].has("until"):
		return "the saved world lost the price or its end"
	w.time += (days - 1) * Clock.DAY
	Hardening.day(w, defs)
	if _failures(pc).is_empty():
		return "worn off a day early"
	w.time += Clock.DAY
	Hardening.day(w, defs)
	if not _failures(pc).is_empty():
		return "still paid after %d days" % days
	return _problems(w)


func an_old_failure_wears_off_from_load() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.modifiers.append({"need": "warmth", "rate_mult": 1.1, "source": "experiment:firebolt"})
	pc.modifiers.append({"need": "food", "rate_mult": 0.9, "source": "people:elf"})
	var w2: World = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs).world
	var f := _failures(w2.pc_entity())
	if f.size() != 1 or int(f[0].get("until", -1)) != w2.time + Magic.failed_cost_days(defs) * Clock.DAY:
		return "an old world's failure should wear off a season from load: %s" % [f]
	for m in w2.pc_entity().modifiers:
		if String(m.source) == "people:elf" and m.has("until"):
			return "an ordinary modifier was given an end"
	return ""


# --- 2. a head's death -----------------------------------------------------------------------------

## The player's village with an NPC head and the player the longest settled after them:
## [world, head, stand-in].
func _death_setup() -> Array:
	var w := _world()
	var pc := w.pc_entity()
	var home := ""
	var most := -1
	for pl in w.map.places:
		var k: int = Places.members(w, String(pl.id)).filter(func(m): return Trouble._grown(w, defs, m)).size()
		if k > most:
			most = k
			home = String(pl.id)
	Strikeout._settle(w, defs, pc, home, Places.area(w, home), Vector2i(-1, -1))
	pc.born = mini(int(pc.born), w.time - 25 * Clock.year_seconds(defs.config.calendar))
	var grown: Array = Places.members(w, home).filter(func(m): return m.alive and m.kind == "person" and Trouble._grown(w, defs, m))
	if grown.size() < 3:
		return [w, null, null]
	var head = grown.filter(func(m): return m != pc)[0]
	var pid: int = int(w.place_ids.get(home, -1))
	var since := {head.id: 1, pc.id: 2}
	var n := 3
	for m in grown:
		var s: int = int(since.get(m.id, n))
		n += 1
		for b in Social.bonds_of(w, m.id, "home"):
			if int(b.b) == pid:
				b["since"] = s
	var pe = Trouble.place_entity(w, home)
	pe.ai["head"] = head.id
	for ev in w.events:   # (no founder heading it by right)
		if ev.kind == "founded" and String(ev.data.get("place", "")) == home:
			ev.data["place"] = "-"
	var standin = Trouble._longest(w, home, grown.filter(func(m): return m != pc and m != head), null)
	return [w, head, standin, home]


func a_death_asks_the_player() -> String:
	var r := _death_setup()
	var w: World = r[0]
	var head = r[1]
	if head == null:
		return "too few at home"
	var standin = r[2]
	var home: String = r[3]
	var pc := w.pc_entity()
	Needs.die(w, defs, head, "old age")
	var now = Trouble.decider(w, defs, home)
	if now == pc:
		return "the player was made head without being asked"
	if now != standin:
		return "the next in line should stand in (%s), not %s" % [standin, now]
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != "headship" or not p.has("dead"):
		return "no headship card for the death: %s" % [p]
	var words := Petitions.words(w, defs, p)
	if not words.contains(head.name) or not words.contains(standin.name):
		return "the words should name the dead and the one standing in: '%s'" % words
	if Trouble.decider(w, defs, home) != standin:
		return "asked again, the stand-in should still stand in"
	if Commands.apply(w, defs, {"type": "petition", "choice": "take"}) != "" or Trouble.decider(w, defs, home) != pc:
		return "Take it should make the player head (%s)" % [Trouble.decider(w, defs, home)]
	if Trouble.place_entity(w, home).ai.has("head_wait"):
		return "the wait mark should go"
	return _problems(w)


func letting_the_stand_in_keep_it() -> String:
	var r := _death_setup()
	var w: World = r[0]
	if r[1] == null:
		return "too few at home"
	var standin = r[2]
	var home: String = r[3]
	Needs.die(w, defs, r[1], "old age")
	Trouble.decider(w, defs, home)
	if Commands.apply(w, defs, {"type": "petition", "choice": "other"}) != "":
		return "Let someone else refused"
	if Trouble.decider(w, defs, home) != standin:
		return "the stand-in should keep it, not %s" % [Trouble.decider(w, defs, home)]
	# an NPC next in line takes it at once: no card
	var r2 := _death_setup()
	var w2: World = r2[0]
	var pc2 := w2.pc_entity()
	var home2: String = r2[3]
	var pid: int = int(w2.place_ids.get(home2, -1))
	for b in Social.bonds_of(w2, pc2.id, "home"):
		if int(b.b) == pid:
			b["since"] = w2.time
	Needs.die(w2, defs, r2[1], "old age")
	var now = Trouble.decider(w2, defs, home2)
	if now == pc2 or now == null or not Petitions.pending(w2).is_empty():
		return "an NPC next in line should take it at once (head %s, petition %s)" % [now, Petitions.pending(w2)]
	return _problems(w)


# --- 3. far lands may repeat ------------------------------------------------------------------------

func far_lands_may_repeat() -> String:
	var lands := 0
	var repeats := 0
	for sd in 60:
		var r := RandomNumberGenerator.new()
		r.seed = 1000 + sd
		var ks: Array = Atlas._kinds(defs, r, 10)
		var seen := {}
		lands += 1
		for k in ks:
			if seen.has(k):
				repeats += 1
				break
			seen[k] = 1
	print("  far lands with a kind twice: %d of %d" % [repeats, lands])
	if repeats == 0:
		return "no far land repeats a kind"
	if repeats == lands:
		return "every far land repeats a kind: it should be now and then"
	# (0.97: the first map's first village is a village of a drawn kind too, so its eleven villages
	# draw from ten kinds: one kind comes twice, and none more; it was ten villages, all different)
	var n_kinds: int = (defs.config.mapgen.kinds as Array).size()
	for sd in [3, 7]:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd)
		var kinds := {}
		for v in src.kinds.values():
			kinds[v] = int(kinds.get(v, 0)) + 1
		var twice := 0
		for v in kinds:
			if int(kinds[v]) > 2:
				return "seed %d: the first map has %s %d times" % [sd, v, kinds[v]]
			if int(kinds[v]) == 2:
				twice += 1
		if twice > maxi(0, src.kinds.size() - n_kinds):
			return "seed %d: the first map repeats %d kinds with %d villages of %d kinds: %s" % [sd, twice, src.kinds.size(), n_kinds, kinds]
	return ""


# --- 4. looks of their own ----------------------------------------------------------------------------

func _ch(src: Dictionary, x: int, y: int) -> String:
	var rows: PackedStringArray = src.rows
	if y < 0 or y >= rows.size() or x < 0 or x >= rows[y].length():
		return ""
	return rows[y][x]


func fishers_guards_and_healers_look_their_own() -> String:
	var seen := {}
	for sd in [1, 3, 5, 7]:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd)
		for pl in src.meta.places:
			if not src.kinds.has(pl.id):
				continue
			var kind := String(src.kinds[pl.id])
			if not kind in ["fishers", "guards", "healers"]:
				continue
			var a: Array = pl.area
			var area := Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
			var at := area.position + Vector2i(15, 11)
			var types := {}
			for s in src.meta.structures:
				if area.grow(2).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
					types[String(s.type)] = int(types.get(String(s.type), 0)) + 1
			match kind:
				"fishers":
					if int(types.get("drying_rack", 0)) < 1:
						return "seed %d %s: fishers with no drying rack (%s)" % [sd, pl.id, types]
					if int(types.get("coracle", 0)) + int(types.get("raft", 0)) < 1:
						return "seed %d %s: fishers with no boat drawn up" % [sd, pl.id]
				"guards":
					if int(types.get("palisade", 0)) + int(types.get("palisade_ns", 0)) < 2:
						return "seed %d %s: a guards' yard with no palisade (%s)" % [sd, pl.id, types]
					if int(types.get("watchtower", 0)) < 1:
						return "seed %d %s: guards with no watch spot (%s)" % [sd, pl.id, types]
				"healers":
					var beds := 0
					for y in range(at.y - 7, at.y + 8):
						for x in range(at.x - 9, at.x + 10):
							var c := _ch(src, x, y)
							if (c == "," or c == "b") and _ch(src, x + 1, y) == c and _ch(src, x - 1, y) == c \
									and _ch(src, x, y + 1) == c and _ch(src, x + 1, y + 1) == c and _ch(src, x - 1, y + 1) == c:
								beds += 1
					if beds < 1:
						return "seed %d %s: healers with no herb garden" % [sd, pl.id]
			seen[kind] = int(seen.get(kind, 0)) + 1
	print("  looked at: %s" % [seen])
	for k in ["fishers", "guards", "healers"]:
		if not seen.has(k):
			return "no %s village in the seeds looked at" % k
	return ""


## 0.94 (the designer: a guard village's palisade a full ring with one gate): with the stretches
## solid, the guards' yard has one way in, three tiles wide, every building of theirs but the
## fields is inside it, and the inside reaches the land outside (and their fields) by the gate.
func a_guard_ring_has_one_gate() -> String:
	var n := 0
	for sd in [1, 3, 5, 7, 9, 11]:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd)
		var rows: PackedStringArray = src.rows
		var mw: int = rows[0].length()
		var mh: int = rows.size()
		for pl in src.meta.places:
			if String(src.kinds.get(pl.id, "")) != "guards":
				continue
			var a: Array = pl.area
			var area := Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
			var wall := {}
			var ring := Rect2i()
			var inside := []
			for st in src.meta.structures:
				var p := Vector2i(int(st.pos[0]), int(st.pos[1]))
				if not area.grow(8).has_point(p):
					continue
				var fp: Array = defs.get_def("structures", String(st.type)).footprint
				var r := Rect2i(p, Vector2i(int(fp[0]), int(fp[1])))
				if String(st.type) in ["palisade", "palisade_ns"]:
					ring = r if ring.size == Vector2i.ZERO else ring.merge(r)
					for dy in r.size.y:
						for dx in r.size.x:
							wall[p + Vector2i(dx, dy)] = true
				elif area.has_point(p):
					inside.append([String(st.type), r])
			if ring.size == Vector2i.ZERO:
				return "seed %d %s: guards with no ring" % [sd, pl.id]
			var walk := func(t: Vector2i) -> bool:
				return t.x >= 0 and t.y >= 0 and t.x < mw and t.y < mh and not wall.has(t) and not rows[t.y][t.x] in ["~", "^", "%"]
			# the ring's outline tiles that are walkable: the gate (and only the gate)
			var gaps := []
			for x in range(ring.position.x, ring.end.x):
				for y in [ring.position.y, ring.end.y - 1]:
					if walk.call(Vector2i(x, y)):
						gaps.append(Vector2i(x, y))
			for y in range(ring.position.y + 1, ring.end.y - 1):
				for x in [ring.position.x, ring.end.x - 1]:
					if walk.call(Vector2i(x, y)):
						gaps.append(Vector2i(x, y))
			if gaps.size() > 3:
				return "seed %d %s: %d open tiles in the ring, not one gate: %s" % [sd, pl.id, gaps.size(), gaps.slice(0, 8)]
			if gaps.is_empty():
				return "seed %d %s: the ring has no gate" % [sd, pl.id]
			for it in inside:
				if String(it[0]) != "field" and not ring.encloses(it[1]):
					return "seed %d %s: a %s outside the ring" % [sd, pl.id, it[0]]
			# from the middle, out by the gate: the land outside is reached
			var start := ring.get_center()
			var seen := {start: true}
			var q := [start]
			var out := false
			while not q.is_empty() and not out:
				var t: Vector2i = q.pop_back()
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var u: Vector2i = t + d
					if seen.has(u) or not walk.call(u):
						continue
					if not ring.has_point(u):
						out = true
						break
					seen[u] = true
					q.append(u)
			if not out:
				return "seed %d %s: the yard is walled in" % [sd, pl.id]
			n += 1
	print("  rings: %d" % n)
	return "" if n > 0 else "no guard village in the seeds looked at"

## 0.94 (the designer, 2026-12-19: older worlds' guard villages rung too, once): a made map's guard
## villages with their rings taken away and the stamp cleared, as a world from before 0.94 is, are
## closed into a ring with one gate by Rings.ensure: every building but the fields inside, nothing
## built over, the yard reaching the land outside; and only once.
func an_old_guard_village_is_rung() -> String:
	var n := 0
	for sd in [1, 3, 5]:
		Mapgen._made = {}
		var w := World.new()
		w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made", "map_seed": sd})
		w._defs = defs
		var guards := []
		for pl in w.map.places:
			if Rings.kind_of(w, String(pl.id)) == "guards":
				guards.append(pl)
		if guards.is_empty():
			continue
		w.structures = w.structures.filter(func(st): return not String(st.type) in ["palisade", "palisade_ns"])
		w.index_structures(defs)
		var before := w.structures.size()
		var home = w.entities[w.homestead]
		home.ai.erase(Rings.STAMP)
		var rung := Rings.ensure(w, defs)
		if rung.size() != guards.size():
			return "seed %d: %d guard villages, %d rung" % [sd, guards.size(), rung.size()]
		for i in guards.size():
			var pl: Dictionary = guards[i]
			var msg := _ring_ok(w, pl, rung.filter(func(x): return x[0] == String(pl.id))[0][4])
			if msg != "":
				return "seed %d: %s" % [sd, msg]
			n += 1
		var p := _problems(w)
		if p != "":
			return "seed %d: %s" % [sd, p]
		var after := w.structures.size()
		if not Rings.ensure(w, defs).is_empty() or w.structures.size() != after:
			return "seed %d: rung twice" % sd
		var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
		if r.world == null or int(r.world.entities[r.world.homestead].ai.get(Rings.STAMP, 0)) != 1:
			return "seed %d: the stamp didn't round-trip" % sd
		print("  seed %d: %s (%d stretches laid)" % [sd, rung.map(func(x): return x[1]), after - before])
	return "" if n > 0 else "no guard village in the seeds looked at"


## A guard village's ring on a live world: the palisade round its built ground has one gate of three
## open tiles (unwalkable ground closes the rest), every building of its own but the fields inside,
## nothing standing on a wall's tile but the wall, and the yard reaches the land outside.
func _ring_ok(w: World, pl: Dictionary, ring: Rect2i) -> String:
	var base := Rect2i(pl.get("base", pl.area))
	var wall := {}
	for st in w.structures:
		if not String(st.type) in ["palisade", "palisade_ns"]:
			continue
		var r := Doors.rect(defs, st)
		if not ring.intersects(r):
			continue
		for dy in r.size.y:
			for dx in r.size.x:
				wall[r.position + Vector2i(dx, dy)] = true
	if wall.is_empty():
		return "%s has no ring" % pl.id
	for st in w.structures:
		if String(st.type) in ["palisade", "palisade_ns"]:
			continue
		var r := Doors.rect(defs, st)
		for t in wall:
			if r.has_point(t):
				return "%s: a wall over a %s" % [pl.id, st.type]
		if base.intersects(r) and String(st.type) != "field" and not Rings._left_out(defs, String(st.type)) and not ring.encloses(r):
			return "%s: a %s outside the ring" % [pl.id, st.type]
	var walk := func(t: Vector2i) -> bool:
		return t.x >= 0 and t.y >= 0 and t.x < w.map.width and t.y < w.map.height and not wall.has(t) and w.map.walkable(t)
	var gaps := []
	for x in range(ring.position.x, ring.end.x):
		for y in [ring.position.y, ring.end.y - 1]:
			if walk.call(Vector2i(x, y)):
				gaps.append(Vector2i(x, y))
	for y in range(ring.position.y + 1, ring.end.y - 1):
		for x in [ring.position.x, ring.end.x - 1]:
			if walk.call(Vector2i(x, y)):
				gaps.append(Vector2i(x, y))
	if gaps.size() > 3:
		return "%s: %d open tiles in the ring, not one gate: %s" % [pl.id, gaps.size(), gaps.slice(0, 8)]
	if gaps.is_empty():
		return "%s: the ring has no gate" % pl.id
	var start := ring.get_center()
	var seen := {start: true}
	var q := [start]
	while not q.is_empty():
		var t: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var u: Vector2i = t + d
			if seen.has(u) or not walk.call(u):
				continue
			if not ring.has_point(u):
				return ""
			seen[u] = true
			q.append(u)
	return "%s: the yard is walled in" % pl.id


# --- 5. walls ------------------------------------------------------------------------------------------

func a_palisade_climb_weighs_four_tiles() -> String:
	var w := Duel.world(defs, 908)
	var raider = Duel.person(w, defs, "Raider", w.pc_entity().pos + Vector2i(3, 3), ["club"], "aggressive", "melee")
	var run: float = Combat._charge(defs, raider, w)
	var per: float = Combat._pace(defs, raider) / run / float(defs.config.combat.round_seconds)
	var climb := int(defs.get_def("structures", "palisade").climb_rounds)
	# over: the wall's tile climbed and two steps; round: n tiles
	for n in range(1, 30):
		if Combat.climb_is_shorter(defs, raider, n, 3, climb, run):
			print("  a palisade is climbed when the way round is %d tiles or more (%.2f rounds a tile)" % [n, per])
			if n < 7:
				return "climbed with only %d tiles round: a climb should weigh four tiles" % n
			var stone := int(defs.get_def("structures", "stone_wall").climb_rounds)
			if Combat.climb_is_shorter(defs, raider, n, 3, stone, run):
				return "a stone wall should weigh more than a palisade"
			return ""
	return "never climbed"


# --- 6. a raider going home ----------------------------------------------------------------------------

func a_raider_going_home_is_let_go() -> String:
	var w := Duel.world(defs, 911)
	var at: Vector2i = Duel.wild_tile(w, w.pc_entity().pos, 14, 8)
	var defender = Duel.person(w, defs, "Defender", at, ["spear"], "defensive", "melee")
	var raider = Duel.person(w, defs, "Raider", at + Vector2i(6, 0), ["club"], "aggressive", "melee")
	Combat.engage(w, defs, defender, raider)
	defender.combat["hold"] = true
	raider.ai["raid"] = {"stage": "returning"}
	if not Combat.stale_pair(raider, defender):
		return "a raider going home, held by a defender standing six tiles off, should be stale"
	Combat._prune(w, defs, raider)
	Combat._prune(w, defs, defender)
	if raider.combat.get("engaged_by", []).has(defender.id) or defender.combat.has("target"):
		return "the stand-off should be let go (raider %s, defender %s)" % [raider.combat, defender.combat]
	# beside them, a fight is a fight still
	var d2 = Duel.person(w, defs, "Defender2", at + Vector2i(0, 4), ["spear"], "defensive", "melee")
	var r2 = Duel.person(w, defs, "Raider2", at + Vector2i(1, 4), ["club"], "aggressive", "melee")
	Combat.engage(w, defs, d2, r2)
	d2.combat["hold"] = true
	r2.ai["raid"] = {"stage": "returning"}
	Combat._prune(w, defs, d2)
	if not d2.combat.has("target"):
		return "a raider beside the defender is still fought"
	return ""


# --- 7. the cart down to fight -------------------------------------------------------------------------

func the_cart_goes_down_to_fight() -> String:
	var w := Duel.world(defs, 913)
	var at: Vector2i = Duel.wild_tile(w, w.pc_entity().pos, 14, 8)
	for who in ["pc", "npc"]:
		var e = w.pc_entity() if who == "pc" else Duel.person(w, defs, "Hauler", at + Vector2i(0, 3), ["spear"], "defensive", "melee")
		if who == "pc":
			e.pos = at
		Inventory.add(e.inventory, "handcart", 1)
		w.ledger_change("handcart", 1)
		Inventory.add(e.inventory, "stone", 40)
		w.ledger_change("stone", 40)
		var foe = Duel.person(w, defs, "Foe" + who, e.pos + Vector2i(4, 0), ["club"], "aggressive", "melee")
		foe.hostile = true
		var base: float = float(defs.config.person.carry_weight) * float(e.attributes.get("strength", 10)) / 10.0
		Combat.engage(w, defs, foe, e)
		if e.combat.is_empty():
			Combat.engage(w, defs, e, foe)
		if Inventory.count(e.inventory, "handcart") > 0:
			return "%s: the cart should go down as the fight starts" % who
		if Inventory.weight(defs, e.inventory) > base + 1e-6:
			return "%s: still over the carry limit without the cart (%.1f of %.1f)" % [who, Inventory.weight(defs, e.inventory), base]
		var pile = Commands.pile_at(w, defs, e.pos)
		if pile == null:
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				pile = Commands.pile_at(w, defs, e.pos + dv)
				if pile != null:
					break
		if pile == null or Inventory.count(pile.storage, "handcart") != 1:
			return "%s: no pile with the cart in it where they stood" % who
		var evs := w.events.filter(func(ev): return ev.kind == "dropped_for_fight" and int(ev.who[0]) == e.id)
		if evs.is_empty():
			return "%s: not recorded" % who
	return _problems(w)


# --- the designer's world (`--playtest <world.json>`) ---------------------------------------------------

func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	var af := FileAccess.open(playtest.get_base_dir().path_join("atlas.json"), FileAccess.READ)
	if af != null and w.cell != "":
		w.atlas = Store.atlas_from(JSON.parse_string(af.get_as_text()))
		var rung := Rings.ensure(w, defs)
		print("  rung: %s" % [rung])
		for x in rung:
			for pl in w.map.places:
				if String(pl.id) == x[0]:
					var msg := _ring_ok(w, pl, x[4])
					if msg != "":
						return msg
		if not Rings.ensure(w, defs).is_empty():
			return "rung twice"
	var open := 0
	for e in w.entities.values():
		for m in e.modifiers:
			if String(m.get("source", "")).begins_with("experiment:"):
				if not m.has("until"):
					return "an old failure left without an end"
				open += 1
	const Sim := preload("res://sim/sim.gd")
	Sim.run(w, defs, Clock.DAY)
	var after := Invariants.check(w, defs)
	print("  loaded; %d failures' prices now wear off; a day on, %d invariant notes (%d before)" % [open, after.size(), before])
	if after.size() > before:
		return "new invariant problems: %s" % [after]
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	return "" if r2.world != null else "the day-on world didn't round-trip"
