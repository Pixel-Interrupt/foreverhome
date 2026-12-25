extends SceneTree
## 0.96 (the designer's 12-17 playtest notes and the answers to 0.95): piles weather, the craft
## warning names its cause, only the head renames, influence lines meet halfway, a boat passes a bay
## and stops at a fork, a far sung sapling grows wild, felling covenants keep out of each other's
## bounds, the News filters, tall tales; the last on the designer's newest world.
## tests/test_polish096.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
## `-- --only <name> ...` runs just those; `--playtest <world.json>` the designer's world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Piles := preload("res://sim/systems/piles.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Building := preload("res://sim/systems/building.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const NewsFind := preload("res://sim/systems/news_find.gd")
const Known := preload("res://sim/systems/known.gd")
const Tales := preload("res://sim/systems/tales.gd")
const Explore := preload("res://sim/systems/explore.gd")
const News := preload("res://sim/systems/news.gd")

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
	for name in ["piles_weather", "weathering_reloads_the_same", "the_warning_names_its_cause", "only_the_head_renames",
			"influence_lines_meet_halfway", "a_bay_is_passed_and_a_fork_stops", "a_far_sung_sapling_grows_wild",
			"felling_covenants_keep_out_of_each_others_bounds", "news_finds_who_you_have_word_of", "tales_go_round",
			"a_false_tale_is_found_out", "the_designers_world"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7, people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", people)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p.slice(0, 4)]


func _dry(w: World, p: Vector2i) -> bool:
	return w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null \
			and not w.bridge_at(p) and Building.plan_at(w, defs, p) == null and w.map.place_at(p).is_empty()


## A block of dry open ground `size` big (a margin of 2 round it), nearest `near`.
func _block(w: World, near: Vector2i, size: Vector2i) -> Vector2i:
	for r in range(0, 160, 3):
		for dy in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dy)) != r and r > 0:
					continue
				var o := near + Vector2i(dx, dy)
				var ok := true
				for y in range(o.y - 2, o.y + size.y + 2):
					for x in range(o.x - 2, o.x + size.x + 2):
						if not _dry(w, Vector2i(x, y)):
							ok = false
							break
					if not ok:
						break
				if ok:
					return o
	return Vector2i(-1, -1)


# --- piles weather -------------------------------------------------------------------------------

func _wild_pile(w: World) -> Dictionary:
	var pc = w.pc_entity()
	var at := _block(w, pc.pos + Vector2i(60, 30), Vector2i(1, 1))
	var s: Dictionary = w.add_structure(defs, "pile", at)
	for st in [["poles", 30], ["hide", 4], ["stone", 10], ["axe", 1]]:
		Inventory.add(s.storage, String(st[0]), int(st[1]))
		w.ledger_change(String(st[0]), int(st[1]))
	return s


func _count(s: Dictionary, item: String) -> int:
	return Inventory.count(s.storage, item)


func piles_weather() -> String:
	var w := _world(7, false)
	var s := _wild_pile(w)
	var t0: int = w.time
	if not Piles.keeps(defs, "stone") or not Piles.keeps(defs, "axe") or Piles.keeps(defs, "poles") or Piles.keeps(defs, "hide"):
		return "keeps: stone %s, axe %s, poles %s, hide %s" % [Piles.keeps(defs, "stone"), Piles.keeps(defs, "axe"), Piles.keeps(defs, "poles"), Piles.keeps(defs, "hide")]
	var at30 := -1
	for d in range(1, 121):
		w.time = t0 + d * Clock.DAY
		Piles.weather(w, defs)
		if d < Piles.WEATHER_GRACE_DAYS and _count(s, "poles") != 30:
			return "the poles weathered on day %d, inside the grace" % d
		if d == 30:
			at30 = _count(s, "poles")
	print("  (poles: 30 on the day, %d after two seasons, %d after eight; hide %d; stone %d; axe %d)" % [at30, _count(s, "poles"), _count(s, "hide"), _count(s, "stone"), _count(s, "axe")])
	if at30 < 0 or at30 > 10:
		return "after two seasons %d of 30 poles were left (want 10 or fewer)" % at30
	if at30 == 0:
		return "the poles were all gone in two seasons (a couple of seasons, not at once)"
	if _count(s, "poles") != 0 or _count(s, "hide") != 0:
		return "after eight seasons: poles %d, hide %d" % [_count(s, "poles"), _count(s, "hide")]
	if _count(s, "stone") != 10 or _count(s, "axe") != 1:
		return "stone %d, axe %d: they keep" % [_count(s, "stone"), _count(s, "axe")]
	if w.structure_at(Vector2i(int(s.pos[0]), int(s.pos[1]))) == null:
		return "the pile went with stone still on it"
	# a pile of only weathering things goes when it's empty
	var s2: Dictionary = w.add_structure(defs, "pile", Vector2i(int(s.pos[0]) + 2, int(s.pos[1])))
	Inventory.add(s2.storage, "poles", 2)
	w.ledger_change("poles", 2)
	for d in range(1, 91):
		w.time += Clock.DAY
		Piles.weather(w, defs)
	if w.structures.has(s2):
		return "an emptied pile stayed"
	return _problems(w)


func weathering_reloads_the_same() -> String:
	var w := _world(7, false)
	var s := _wild_pile(w)
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var t0: int = w.time
	for d in range(1, 11):
		w.time = t0 + d * Clock.DAY
		Piles.weather(w, defs)
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return "didn't reload: %s" % [r.error]
	var w2: World = r.world
	w2._defs = defs
	for d in range(11, 26):
		for x in [w, w2]:
			x.time = t0 + d * Clock.DAY
			Piles.weather(x, defs)
	var a = w.structure_at(at)
	var b = w2.structure_at(at)
	var sa := JSON.stringify(a.storage if a != null else [])
	var sb := JSON.stringify(b.storage if b != null else [])
	if sa != sb:
		return "the reloaded pile went on differently: %s against %s" % [sb, sa]
	return _problems(w2)


# --- the craft warning ---------------------------------------------------------------------------

func the_warning_names_its_cause() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	if Quality.unfit_word(defs, pc) != "":
		return "fit, but the word is \"%s\"" % Quality.unfit_word(defs, pc)
	pc.needs["rest"] = 5.0
	var tired := Quality.unfit_word(defs, pc)
	pc.needs["rest"] = 100.0
	Injuries.inflict(w, defs, pc, "deep_cut")
	var hurt := Quality.unfit_word(defs, pc)
	pc.injuries.clear()
	Disease.fall_ill(w, defs, pc, "fever")
	var c: Dictionary = pc.conditions[-1]
	var stages: Array = defs.get_def("diseases", "fever").stages
	for k in stages.size():
		if float(stages[k].get("effects", {}).get("capacity", 1.0)) < 0.9:
			c.stage = k
			break
	var sick := Quality.unfit_word(defs, pc)
	print("  (tired: %s; hurt: %s; sick: %s)" % [tired, hurt, sick])
	if tired != "Tired" or hurt != "Hurt" or sick != "Sick":
		return "tired \"%s\", hurt \"%s\", sick \"%s\"" % [tired, hurt, sick]
	return ""


# --- renaming -----------------------------------------------------------------------------------

func only_the_head_renames() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var head = Places.head_of(w, defs, home)
	if head == null:
		return "(the homestead has no head)"
	if head.id == pc.id:
		if not Villages.may_rename(w, pc, home):
			return "the head may not rename"
	elif Villages.may_rename(w, pc, home) or Villages.rename_refusal(w, defs, pc, home, "Ashby") == "":
		return "the player, not the head (%s is), may rename" % head.name
	if not Villages.may_rename(w, head, home):
		return "the head may not rename"
	return ""


# --- influence lines ------------------------------------------------------------------------------

func influence_lines_meet_halfway() -> String:
	# two grounds ten tiles apart, each border reaching twelve past it: they meet at the middle
	var a := Rect2i(0, 0, 10, 10)
	var b := Rect2i(20, 0, 10, 10)
	var ma := Culture.push(a.grow(12), a, b)
	var mb := Culture.push(b.grow(12), b, a)
	if ma.intersects(mb) or not ma.encloses(a) or not mb.encloses(b):
		return "pushed: %s and %s (grounds %s, %s)" % [ma, mb, a, b]
	if ma.end.x != mb.position.x:
		return "a gap between the lines: %s, %s" % [ma, mb]
	for sd in [3, 7, 11]:
		var w := _world(sd, true)
		var ids := []
		for pl in w.map.places:
			if w.place_ids.has(String(pl.id)):
				ids.append(String(pl.id))
		for x in ids:
			for y in ids:
				if x >= y or Culture.quarter_of(w, x) == y or Culture.quarter_of(w, y) == x:
					continue
				var bx := Culture.shown_border(w, x)
				var by := Culture.shown_border(w, y)
				var ax := Places.area(w, x)
				var ay := Places.area(w, y)
				if ax.intersects(ay):
					continue   # grounds that touch keep their lines
				if bx.intersects(by):
					return "seed %d: %s's line %s and %s's %s overlap" % [sd, x, bx, y, by]
				if not bx.encloses(ax):
					return "seed %d: %s's line %s leaves out its own ground %s" % [sd, x, bx, ax]
	return ""


# --- boats ----------------------------------------------------------------------------------------

func _line(from: Vector2i, d: Vector2i, n: int) -> Array:
	var out := []
	for k in n:
		out.append(from + d * k)
	return out


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _sail(w: World, pc, most := 6 * Clock.HOUR) -> Array:
	var seen := [pc.pos]
	var t0: int = w.time
	while w.time - t0 < most and pc.action != null:
		Sim.run(w, defs, Sim.TICK)
		_feed(pc)
		if pc.pos != seen[-1]:
			seen.append(pc.pos)
	return seen


## A channel east along y 0 (x 0..8); at its end a T: north `north` tiles up x 8, south 6 tiles.
func _tee(north: int) -> Array:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var o := _block(w, pc.pos + Vector2i(30, 10), Vector2i(14, 16))
	if o.x < 0:
		return [null, null]
	o += Vector2i(2, 8)
	for p: Vector2i in _line(o, Vector2i(1, 0), 9) + _line(o + Vector2i(8, -1), Vector2i(0, -1), north) + _line(o + Vector2i(8, 1), Vector2i(0, 1), 6):
		w.map.set_terrain(p, "stream")
	var bank := o + Vector2i(-1, 0)
	w.add_structure(defs, "longship", bank)
	pc.pos = bank
	if Commands.apply(w, defs, {"type": "board"}) != "":
		return [null, null]
	if Commands.apply(w, defs, {"type": "set_heading", "dx": 1, "dy": 0}) != "":
		return [null, null]
	return [w, o]


func a_bay_is_passed_and_a_fork_stops() -> String:
	# north two deep: a bay; the way on is south, and the boat takes it
	var r := _tee(2)
	if r[0] == null:
		return "(no dry block, or couldn't set out)"
	var w: World = r[0]
	var o: Vector2i = r[1]
	var pc = w.pc_entity()
	var seen := _sail(w, pc)
	print("  (two deep: ended %s at %s, %s)" % [pc.ai.get("sail_end", ""), pc.pos - o, "went south" if seen.has(o + Vector2i(8, 3)) else "didn't go south"])
	if seen.has(o + Vector2i(8, -1)) or not seen.has(o + Vector2i(8, 3)):
		return "with a bay two deep to the north, the boat went %s" % [seen.map(func(p): return p - o)]
	if String(pc.ai.get("sail_end", "")) == "fork":
		return "stopped at a fork that is a bay"
	var p1 := _problems(w)
	if p1 != "":
		return p1
	# north three deep: a fork; it stops at the T
	r = _tee(3)
	w = r[0]
	o = r[1]
	pc = w.pc_entity()
	seen = _sail(w, pc)
	print("  (three deep: ended %s at %s)" % [pc.ai.get("sail_end", ""), pc.pos - o])
	if pc.pos != o + Vector2i(8, 0) or String(pc.ai.get("sail_end", "")) != "fork":
		return "with three deep north and six south, at %s, %s (want a fork at the T)" % [pc.pos - o, pc.ai.get("sail_end", "")]
	return _problems(w)


# --- a sung sapling -------------------------------------------------------------------------------

func _forest_spot(w: World, from: Vector2i, least: int, most: int) -> Vector2i:
	for r in range(least, most, 2):
		for dy in range(-r, r + 1):
			for dx in [-r, r]:
				for p: Vector2i in [from + Vector2i(dx, dy), from + Vector2i(dy, dx)]:
					if w.map.in_bounds(p) and w.map.has_tag(p, "forest") and w.structure_at(p) == null and w.map.place_at(p).is_empty():
						return p
	return Vector2i(-1, -1)


func a_far_sung_sapling_grows_wild() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var a := Places.area(w, home)
	var c := a.position + a.size / 2
	var near := _forest_spot(w, c, maxi(a.size.x, a.size.y) / 2 + 2, maxi(a.size.x, a.size.y) / 2 + Saplings.REACH)
	var far := _forest_spot(w, c, 90, 160)
	if near.x < 0 or far.x < 0:
		return "(no woods near and far: %s, %s)" % [near, far]
	var sn: Dictionary = Oaksong.take_tree(w, defs, pc, near)
	var sf: Dictionary = Oaksong.take_tree(w, defs, pc, far)
	if sn.is_empty() or sf.is_empty():
		return "(the song took no tree)"
	print("  (near %s: owner %s, wild %d; far %s: owner %s, wild %d)" % [near, Saplings.owner(w, sn), int(sn.get("wild", 0)), far, Saplings.owner(w, sf), int(sf.get("wild", 0))])
	if Saplings.owner(w, sn) == home and int(sn.get("wild", 0)) != 0:
		return "a sapling within the home's reach grew wild"
	if int(sf.get("wild", 0)) != Saplings.WILD_SUNG or sf.has("tended"):
		return "a sapling far from home: wild %d, tended %s" % [int(sf.get("wild", 0)), sf.has("tended")]
	if Saplings.grown_days(defs, sf) <= Saplings.grown_days(defs, sn) and int(sn.get("wild", 0)) == 0:
		return "the wild one grows no slower: %.1f against %.1f days" % [Saplings.grown_days(defs, sf), Saplings.grown_days(defs, sn)]
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var s2 = r.world.structure_at(far) if r.world != null else null
	if s2 == null or int(s2.get("wild", 0)) != Saplings.WILD_SUNG:
		return "the wild mark didn't survive a reload"
	return _problems(w)


# --- felling covenants ---------------------------------------------------------------------------

func _keep_no_felling(w: World, pid: String) -> void:
	var head = Trouble.decider(w, defs, pid)
	w.entities[int(w.place_ids[pid])].ai[Covenant.KEY] = {"id": "no_felling", "by": head.id if head != null else -1}


func felling_covenants_keep_out_of_each_others_bounds() -> String:
	var w := _world(7, true)
	var h := "homestead"
	var near := ""
	var best := 1 << 30
	var hb := Covenant.bounds_rect(w, h)
	for pl in w.map.places:
		var q := String(pl.id)
		if q == h or not w.place_ids.has(q):
			continue
		var qb := Covenant.bounds_rect(w, q)
		var d := (qb.get_center() - hb.get_center()).length()
		if d < best and qb.intersects(hb.grow(Covenant.OUTSIDE_REACH)):
			best = int(d)
			near = q
	if near == "":
		return "(no village within reach of the homestead's bounds)"
	_keep_no_felling(w, h)
	if not Covenant.neighbours_kept(w, defs, h, "fell").is_empty():
		return "a neighbour without a covenant was kept out of"
	_keep_no_felling(w, near)
	var kept := Covenant.neighbours_kept(w, defs, h, "fell")
	if kept.size() != 1 or kept[0] != Covenant.bounds_rect(w, near):
		return "the neighbour's bounds kept: %s (want %s)" % [kept, Covenant.bounds_rect(w, near)]
	# from the edge of the homestead's bounds facing the neighbour, the spot found is in neither
	var folk := w.living_people().filter(func(o): return o.id != w.pc and Places.home_id(w, o) == h)
	if folk.is_empty():
		return "(nobody at the homestead)"
	var v = folk[0]
	var nb := Covenant.bounds_rect(w, near)
	for proc in ["chop_firewood"]:
		for from: Vector2i in [hb.get_center(), nb.get_center()]:
			var s: Vector2i = Covenant.outside_spot(w, defs, v, proc, "forest", h, from)
			if s.x < 0:
				continue
			if hb.has_point(s) or nb.has_point(s):
				return "from %s the spot %s is inside a kept bounds (%s, %s)" % [from, s, hb, nb]
	print("  (homestead and %s both keep from felling; spots found outside both)" % near)
	return ""


# --- News filters ---------------------------------------------------------------------------------

func news_finds_who_you_have_word_of() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var unknown := ""
	for pl in w.map.places:
		var q := String(pl.id)
		if q != home and w.place_ids.has(q) and Known.of(w, q).is_empty() and not Places.members(w, q).is_empty():
			unknown = q
			break
	# someone at home who knows medicine well is a healer
	var mate = null
	for o in Places.members(w, home):
		if o.id != pc.id:
			mate = o
			break
	if mate == null:
		return "(nobody else at home)"
	mate.skills["medicine"] = 9.0
	var found := NewsFind.find(w, defs, pc, "healers")
	if not found.any(func(r): return int(r.id) == mate.id):
		return "a housemate with medicine 9 isn't listed as a healer: %s" % [found]
	mate.skills["smithing"] = 8.0
	if not NewsFind.find(w, defs, pc, "smiths").any(func(r): return int(r.id) == mate.id):
		return "a housemate with smithing 8 isn't a smith"
	# a teacher: a taught-only skill the player lacks
	pc.skills.erase("medicine")
	var t := NewsFind.find(w, defs, pc, "teachers")
	if not t.any(func(r): return int(r.id) == mate.id and String(r.what).contains("medicine")):
		return "the housemate isn't listed to teach medicine: %s" % [t]
	pc.skills["medicine"] = 1.0
	t = NewsFind.find(w, defs, pc, "teachers")
	if t.any(func(r): return String(r.what).contains("medicine")):
		return "listed to teach medicine the player has: %s" % [t]
	if unknown != "":
		var o = Places.members(w, unknown)[0]
		o.skills["medicine"] = 12.0
		if NewsFind.find(w, defs, pc, "healers").any(func(r): return int(r.id) == o.id):
			return "a healer of %s, a village the household has no word of, was listed" % unknown
		Known.heard(w, {"k": "died", "p": unknown, "t": w.time})
		if not NewsFind.find(w, defs, pc, "healers").any(func(r): return int(r.id) == o.id):
			return "a healer of %s wasn't listed once it was heard of" % unknown
	else:
		print("  (every village already known: the unknown half not tried)")
	# nearest first
	var all := NewsFind.find(w, defs, pc, "healers")
	for k in range(1, all.size()):
		var da: int = maxi(absi(all[k - 1].at.x - pc.pos.x), absi(all[k - 1].at.y - pc.pos.y))
		var db: int = maxi(absi(all[k].at.x - pc.pos.x), absi(all[k].at.y - pc.pos.y))
		if da > db:
			return "not nearest first: %s" % [all]
	if NewsFind.find(w, defs, pc, "traders").size() > NewsFind.MOST:
		return "more than %d listed" % NewsFind.MOST
	return ""


# --- tall tales -----------------------------------------------------------------------------------

func tales_go_round() -> String:
	var w := _world(7, true)
	var site_at := []
	for s in Explore.sites(w, defs):
		site_at.append(Explore.centre(defs, s))
	var types := Tales.FALSE_TYPES.filter(func(t): return defs.has("structures", t))
	var ore := Tales.deposits(w, defs)
	if ore.is_empty():
		return "(no ore on the map)"
	var n_site := 0
	var n_ore := 0
	var n_true := 0
	var seasons := 40
	var t0: int = w.time
	var sd := int(defs.config.calendar.season_days)
	for k in seasons:
		w.time = t0 + k * sd * Clock.DAY
		for pl in w.map.places:
			var id := String(pl.id)
			if not w.place_ids.has(id):
				continue
			var c: Vector2i = pl.area.position + pl.area.size / 2
			var a := Tales.tales_of(w, defs, id, c, site_at, types)
			var b := Tales.tales_of(w, defs, id, c, site_at, types)
			if JSON.stringify(a) != JSON.stringify(b):
				return "the same day told two ways: %s, %s" % [a, b]
			for it in a:
				var p := Vector2i(int(it.x), int(it.y))
				if String(it.k) == "site":
					n_site += 1
					if int(it.get("f", 0)) != 1 or site_at.any(func(s): return (s - p).length() <= Tales.CLEAR_OF_SITES):
						return "a false site near a real one, or not marked false: %s" % [it]
					if not w.map.walkable(p):
						return "a false site on ground nobody can stand on: %s" % [it]
				else:
					n_ore += 1
					var on_ore := ore.has(p)
					if int(it.get("f", 0)) == 1:
						if ore.any(func(o): return (o - p).length() <= Tales.CLEAR_OF_ORE):
							return "a false ore tale beside ore: %s" % [it]
					else:
						n_true += 1
						if not on_ore:
							return "a true ore tale not at a deposit: %s" % [it]
	print("  (%d seasons: %d false sites, %d ore tales, %d of them true)" % [seasons, n_site, n_ore, n_true])
	if n_site == 0 or n_ore == 0 or n_true == 0 or n_true * 2 > n_ore:
		return "tales: %d false sites, %d ore, %d true (want some of each, and fewer than half the ore tales true)" % [n_site, n_ore, n_true]
	# a day's news: a village's people carry its tales
	w.time = t0
	Explore.rumours(w, defs)
	return _problems(w)


func a_false_tale_is_found_out() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var at := _block(w, pc.pos + Vector2i(70, -20), Vector2i(1, 1))
	var mate = null
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != pc.id:
			mate = o
	var it := {"k": "site", "p": News._nearest_place(w, at), "t": w.time, "s": "hunters_lodge", "x": at.x, "y": at.y, "f": 1}
	News.learn(w, pc, it, mate.id if mate != null else -1)
	var words := preload("res://view/news_text.gd").words(w, defs, pc.ai.news[-1], pc)
	if not words.begins_with("There's a hunters' lodge"):
		return "a false site is told in other words: \"%s\"" % words
	Tales.note(w, defs, pc)
	var un := Tales.unseen(w)
	if un.size() != 1 or int(un[0][0]) != at.x or int(un[0][1]) != at.y:
		return "the tale wasn't noted: %s" % [un]
	# it survives a reload
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null or Tales.unseen(r.world).size() != 1:
		return "the noted tale didn't survive a reload"
	# the player sees the spot
	Explore.reveal(w, defs, at, 3)
	Tales.note(w, defs, pc)
	if not Tales.unseen(w).is_empty():
		return "seen, the tale is still noted"
	var told := w.events.filter(func(ev): return ev.kind == "tale_false")
	if told.size() != 1 or int(told[0].who[0]) != pc.id:
		return "tale_false: %s" % [told]
	if pc.ai.news.any(func(x): return String(x.k) == "site" and int(x.get("x", -1)) == at.x and int(x.get("y", -1)) == at.y):
		return "the false tale is still in the player's news"
	# 0.97 (the designer: "a lot of 'no sign of a ruin here' toasts despite being in the middle of the
	# village"): retold by a housemate, it is not found out (and toasted) again
	for i in 3:
		News.learn(w, pc, it.duplicate(), mate.id if mate != null else -1)
		Tales.note(w, defs, pc)
	if w.events.filter(func(ev): return ev.kind == "tale_false").size() != 1:
		return "retold, the false tale was found out again: %d times" % w.events.filter(func(ev): return ev.kind == "tale_false").size()
	if pc.ai.news.any(func(x): return String(x.k) == "site" and int(x.get("x", -1)) == at.x and int(x.get("y", -1)) == at.y):
		return "retold, the false tale is back in the player's news"
	var txt := preload("res://view/event_text.gd").told(told[0], w, defs)
	print("  (\"%s\")" % txt)
	if not txt.contains("only a tale"):
		return "the words: \"%s\"" % txt
	# a true ore tale, once seen, leaves the list without a word
	var dep: Vector2i = Tales.deposits(w, defs)[0]
	News.learn(w, pc, {"k": "ore", "p": News._nearest_place(w, dep), "t": w.time, "x": dep.x, "y": dep.y})
	Tales.note(w, defs, pc)
	if not Explore.seen(w, defs, dep) and Tales.unseen(w).size() != 1:
		return "the ore tale wasn't noted"
	Explore.reveal(w, defs, dep, 3)
	Tales.note(w, defs, pc)
	if not Tales.unseen(w).is_empty() or w.events.filter(func(ev): return ev.kind == "tale_false").size() != 1:
		return "a true ore tale, seen: %s" % [Tales.unseen(w)]
	return _problems(w)


# --- the designer's world --------------------------------------------------------------------------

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
	var pc = w.pc_entity()
	var loose := Piles.loose(w, defs).size()
	var kinds := PackedStringArray()
	for k in NewsFind.KINDS:
		kinds.append("%s %d" % [k, NewsFind.find(w, defs, pc, k).size()])
	print("  (%s; %d loose piles; word of: %s)" % [pc.name, loose, ", ".join(kinds)])
	# through a day's turn (the piles weather, the tales go round)
	var to_turn: int = Clock.DAY - w.time % Clock.DAY + 2 * Clock.HOUR
	Sim.run(w, defs, to_turn)
	var after := Invariants.check(w, defs)
	print("  (%d h on: %d loose piles, %d invariant notes (%d before), %d tales noted)" % [to_turn / Clock.HOUR, Piles.loose(w, defs).size(), after.size(), before, Tales.unseen(w).size()])
	if after.size() > before:
		return "new invariant problems: %s" % [after.slice(0, 4)]
	# a reload goes on exactly the same
	var r2 := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	if r2.world == null:
		return "didn't round-trip"
	var w2: World = r2.world
	w2._defs = defs
	Sim.run(w, defs, Clock.HOUR)
	Sim.run(w2, defs, Clock.HOUR)
	var da: Dictionary = JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t")))
	var db: Dictionary = JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "t")))
	da.erase("saved_at_utc")
	db.erase("saved_at_utc")
	var diffs := []
	_diff(da, db, "", diffs)
	if not diffs.is_empty():
		return "a reload went on differently: %s" % [diffs.slice(0, 6)]
	return ""


## Where two saved forms differ (paths, at most 12).
func _diff(a, b, path: String, out: Array) -> void:
	if out.size() >= 12:
		return
	if typeof(a) != typeof(b):
		out.append("%s: %s / %s" % [path, str(a).left(80), str(b).left(80)])
	elif a is Dictionary:
		for k in a:
			if not b.has(k):
				out.append("%s.%s only before" % [path, k])
			else:
				_diff(a[k], b[k], "%s.%s" % [path, k], out)
		for k in b:
			if not a.has(k):
				out.append("%s.%s only after" % [path, k])
	elif a is Array:
		if a.size() != b.size():
			out.append("%s: %d / %d items" % [path, a.size(), b.size()])
		for i in mini(a.size(), b.size()):
			_diff(a[i], b[i], "%s[%d]" % [path, i], out)
	elif a != b:
		out.append("%s: %s / %s" % [path, str(a).left(80), str(b).left(80)])
