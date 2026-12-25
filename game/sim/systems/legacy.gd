extends RefCounted
## A life's mark (0.98, legacy_story). The designer: life stories should tell impact ("healed X
## people, who went on to have Y children; killed X bandits who had slain Y people and looted Z
## coin"; "raised Hearthfold from nothing to a stone fortress and trade hub"; "the food they
## harvested fed their village for X days"), for EVERYONE, NPCs too, from the same record, so a
## character's story keeps unfolding after succession while those they affected live; and NOT
## verbose: impact, not lists, a few lines a life, biggest effects first.
##
## The record is `ai.legacy` on each person (whole numbers only, so it round-trips; no format bump),
## written as the deeds are written: `World.record` hands every event of a kind in `KINDS` to `saw`
## (one dictionary lookup a record for the rest), in every tier and the day step alike, so it is the
## same rule for the player and for anyone. Lists of ids hold at most `MOST`, the oldest folded into
## their count, so the second-order effects (read when the story is opened, view/legacy_text.gd) are
## told for the kept ones:
##   h / hd   the people they healed (treated, knitted, dosed) and the day each was first healed
##   k        the people they killed (beasts are a count: b)
##   t        the people they taught (taught, learned, learned_spell)
##   s        the people they took in
##   *n       how many each list has folded away (hn, kn, tn, sn)
##   fd       food brought in, in whole units of nutrition, from what is raw (gathered, grown, hunted,
##            milked: an item no recipe makes out of food), so cooking isn't counted twice
##   lc / lg  coin and other goods carried off in raids and thefts
##   bn / bp  buildings raised, in all and by the place they stand at {place: n}
##   fo / led  places founded, places headed (new_head)
##   rf       raids turned away
##   pl       {place: [day, people, buildings, food tenths]}: each place they came to live in, as it
##            stood when they came (-1s when not known: a seeded arrival); at most PLACES_MOST
##   end      [place, people, buildings, food tenths]: their home as it stood when they died
## Each land a record of its own (`of`): {cell: record}.
## Older worlds: once on load (`recover`, Codec.from_dict; stamped at founding) the event log is read
## through `saw` (the kinds read here are kept for good in it: World.KEEP_KINDS; `made` is folded
## per person, still counted), with no place snapshots (a place's past is not in the log).
##
## Ties and cost: rides the events every system already writes (Injuries.treat, Remedies, Magic's
## knit and mend, Combat._kill, Raids, Theft, Work, Chronicle's day step, Building.complete,
## founding, Fellowship's and Tutor's lessons, the head's succession); Kin's parent bonds and born
## events for the children; Repute's place-near rule for where a building stands. Cost in the sim:
## a dictionary lookup a record, and for the kinds here a few integer adds (a `made` adds one
## lookup a stack); a place snapshot only on an arrival or a death. All the second-order reading
## is done when a story is opened.

const Lazy := preload("res://sim/core/lazy.gd")

const KEY := "legacy"
const STAMP := "legacy098"     # the homestead entity's ai: the log has been read (or the world is new)
const MOST := 30               # ids kept in a list; past it the oldest is folded into the count
const PLACES_MOST := 8         # places whose arrival is remembered
const NONE := {}

## The events read, and what each tells.
const KINDS := {
	"treated": "heal", "knitted": "heal", "dosed": "heal",
	"killed": "kill", "raided": "loot", "theft": "loot", "made": "made", "built": "built",
	"founded": "found", "founded_village": "found", "founded_home": "found", "new_head": "head",
	"taught": "teach", "learned": "learn", "learned_spell": "learn", "took_in": "took_in",
	"raid_foiled": "foiled", "died": "died",
	"joined": "arrive", "settled": "arrive", "settled_in": "arrive", "moved_in": "arrive", "moved": "arrive",
	"took_refuge": "arrive", "joined_village": "arrive", "exodus": "arrive",
}

const PLACES := "res://sim/systems/places.gd"


## `e`'s record on this land (`ai.legacy` is {land's cell: record}: places, and the people a record
## names, are a land's own, as the history and obituaries are; one map of its own is "_"). The lands
## left are told from their digests (view/lands_digest.gd), as the rest of the player's story is.
static func of(world, e) -> Dictionary:
	if e == null:
		return NONE
	var all = e.ai.get(KEY)
	return all.get(cell_key(world), NONE) if all is Dictionary else NONE


static func cell_key(world) -> String:
	return String(world.cell) if String(world.cell) != "" else "_"


## A new world (World.found): nothing in its log to read; the stamp, so a reload is the same.
static func mark_new(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[STAMP] = 1


## Once on load (Codec.from_dict): the deeds the log holds, read as they would have been.
static func recover(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or home.ai.has(STAMP):
		return
	home.ai[STAMP] = 1
	if world._defs == null:
		world._defs = defs
	_seed_index = {}
	for s in world.structures:
		_seed_index[int(s.id)] = s
	for ev in world.events:
		if KINDS.has(String(ev.kind)):
			_read(world, ev, true)
	_seed_index = {}


## From World.record, for a kind in KINDS.
static func saw(world, ev: Dictionary) -> void:
	if not world.arena.is_empty() or not world.dreaming.is_empty():
		return
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has(STAMP):
		return   # (a world mid-load: `recover` will read it with the rest)
	_read(world, ev, false)


static func _person(world, id):
	var e = world.entities.get(int(id))
	return e if e != null and (e.kind == "person" or e.kind == "child") else null


static func _rec(world, e) -> Dictionary:
	var all = e.ai.get(KEY)
	if not all is Dictionary:
		all = {}
		e.ai[KEY] = all
	var ck := cell_key(world)
	var lg = all.get(ck)
	if not lg is Dictionary:
		lg = {}
		all[ck] = lg
	return lg


static func _add(lg: Dictionary, k: String, n: int) -> void:
	lg[k] = int(lg.get(k, 0)) + n


## Adds `id` to the list `k` (once), folding the oldest past MOST into `k`+"n"; `day` kept beside it
## in `dk` when given. True when it was new.
static func _note(lg: Dictionary, k: String, id: int, dk := "", day := 0) -> bool:
	var l: Array = lg.get(k, [])
	for x in l:
		if int(x) == id:
			return false
	l.append(id)
	var days: Array = lg.get(dk, []) if dk != "" else []
	if dk != "":
		days.append(day)
	if l.size() > MOST:
		l.remove_at(0)
		if dk != "":
			days.remove_at(0)
		_add(lg, k + "n", 1)
	lg[k] = l
	if dk != "":
		lg[dk] = days
	return true


static func _read(world, ev: Dictionary, seeding: bool) -> void:
	var who: Array = ev.get("who", [])
	var data: Dictionary = ev.get("data", NONE)
	var t := int(ev.get("t", world.time))
	match String(KINDS.get(String(ev.kind), "")):
		"heal":
			if who.is_empty():
				return
			var by := int(data.get("by", who[1] if who.size() > 1 else -1))
			var pt := int(who[0])
			if by == pt or by < 0:
				return
			var e = _person(world, by)
			if e != null and _person(world, pt) != null:
				_note(_rec(world, e), "h", pt, "hd", t / 86400)
		"kill":
			if who.size() < 2:
				return
			var e = _person(world, who[0])
			if e == null or int(who[0]) == int(who[1]):
				return
			if String(data.get("animal", "")) != "":
				_add(_rec(world, e), "b", 1)
				return
			var v = world.entities.get(int(who[1]))
			if v != null and v.kind == "animal":
				_add(_rec(world, e), "b", 1)
			else:
				_note(_rec(world, e), "k", int(who[1]))
		"loot":
			if who.is_empty():
				return
			var e = _person(world, who[0])
			var got = data.get("taken", data.get("items", NONE))
			if e == null or not got is Dictionary or (got as Dictionary).is_empty():
				return
			var lg := _rec(world, e)
			for item in got:
				if String(item) == "coin":
					_add(lg, "lc", int(got[item]))
				else:
					_add(lg, "lg", int(got[item]))
		"made":
			if who.is_empty():
				return
			var made = data.get("made", NONE)
			if not made is Dictionary or (made as Dictionary).is_empty():
				return
			var raw := _raw_food(world._defs)
			var n := 0.0
			for item in made:
				n += float(raw.get(String(item), 0.0)) * int(made[item])
			if n > 0.0:
				var e = _person(world, who[0])
				if e != null:
					_add(_rec(world, e), "fd", roundi(n))
		"built":
			if who.is_empty() or data.has("camp"):
				return
			var e = _person(world, who[0])
			if e == null or world._defs == null or not counts_as_building(world._defs, String(data.get("type", ""))):
				return
			var lg := _rec(world, e)
			_add(lg, "bn", 1)
			var s = _structure(world, int(data.get("structure", -1)))
			if s != null:
				var pid: String = Lazy.l("res://sim/systems/repute.gd").near_place(world, world._defs, Vector2i(int(s.pos[0]), int(s.pos[1])))
				if pid != "":
					var bp: Dictionary = lg.get("bp", {})
					bp[pid] = int(bp.get(pid, 0)) + 1
					lg["bp"] = bp
		"found":
			var pid := String(data.get("place", ""))
			var founders: Array = who
			if String(ev.kind) == "founded":
				founders = who.slice(0, 1)
				pid = _place_of_entity(world, int(who[1])) if who.size() > 1 else ""
			if pid == "":
				return
			for id in founders:
				var e = _person(world, id)
				if e == null:
					continue
				var lg := _rec(world, e)
				var fo: Array = lg.get("fo", [])
				if not fo.has(pid):
					fo.append(pid)
					lg["fo"] = fo
				_arrived(world, lg, pid, t, true, seeding)
		"head":
			var e = _person(world, who[0]) if not who.is_empty() else null
			var pid := String(data.get("place", ""))
			if e != null and pid != "":
				var lg := _rec(world, e)
				var hd: Array = lg.get("led", [])
				if not hd.has(pid):
					hd.append(pid)
					lg["led"] = hd
		"teach":
			if who.size() > 1:
				var e = _person(world, who[0])
				if e != null and _person(world, who[1]) != null:
					_note(_rec(world, e), "t", int(who[1]))
		"learn":
			if who.size() > 1:
				var e = _person(world, who[1])
				if e != null and int(who[0]) != int(who[1]) and _person(world, who[0]) != null:
					_note(_rec(world, e), "t", int(who[0]))
		"took_in":
			if who.size() > 1:
				var e = _person(world, who[0])
				if e != null and _person(world, who[1]) != null:
					_note(_rec(world, e), "s", int(who[1]))
		"foiled":
			if who.size() > 1:
				var e = _person(world, who[1])
				if e != null:
					_add(_rec(world, e), "rf", 1)
		"died":
			if seeding or who.is_empty() or world._defs == null:
				return
			var e = _person(world, who[0])
			if e == null or of(world, e).is_empty():
				return
			var pid: String = Lazy.l(PLACES).home_id(world, e)
			if pid != "" and world.place_ids.has(pid):
				var sn := snapshot(world, world._defs, pid)
				_rec(world, e)["end"] = [pid, sn[0], sn[1], sn[2]]
		"arrive":
			var pid := String(data.get("place", data.get("to", "")))
			if pid == "" or pid == "city" or not world.place_ids.has(pid):
				return
			var ids: Array = who if String(ev.kind) in ["joined_village", "exodus"] else who.slice(0, 1)
			for id in ids:
				var e = _person(world, id)
				if e == null:
					continue
				var lg := _rec(world, e)
				if String(ev.kind) == "exodus" and bool(data.get("founded", false)):
					var fo: Array = lg.get("fo", [])
					if not fo.has(pid):
						fo.append(pid)
						lg["fo"] = fo
				_arrived(world, lg, pid, t, false, seeding)


## Their coming to `pid`: the place as it stood (unknown when seeding; nothing when founding it).
static func _arrived(world, lg: Dictionary, pid: String, t: int, founding: bool, seeding: bool) -> void:
	var pl: Dictionary = lg.get("pl", {})
	if pl.has(pid):
		return   # (the first coming is the one that counts)
	var row := [t / 86400, -1, -1, -1]
	if founding:
		row = [t / 86400, 0, 0, 0]
	elif not seeding and world._defs != null:
		var sn := snapshot(world, world._defs, pid)
		row = [t / 86400, sn[0], sn[1], sn[2]]
	pl[pid] = row
	if pl.size() > PLACES_MOST:
		var oldest := ""
		for k in pl:
			if oldest == "" or int(pl[k][0]) < int(pl[oldest][0]):
				oldest = k
		pl.erase(oldest)
	lg["pl"] = pl


## A place as it stands: [people, buildings, food tenths of a day a head].
static func snapshot(world, defs, pid: String) -> Array:
	var Places = Lazy.l(PLACES)
	var fd: Dictionary = Places.food_days(world, defs, pid, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs))
	var b := buildings(world, defs, pid)
	return [int(fd.people), int(b[0]), roundi(float(fd.days) * 10.0)]


## [buildings, of stone, walls, market stalls] standing at a place (its area and a margin round it).
static func buildings(world, defs, pid: String) -> Array:
	var area: Rect2i = Lazy.l(PLACES).area(world, pid)
	if area.size == Vector2i.ZERO:
		return [0, 0, 0, 0]
	area = area.grow(12)
	var n := 0
	var stone := 0
	var walls := 0
	var market := 0
	for s in world.structures:
		if not area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			continue
		var ty := String(s.type)
		if not counts_as_building(defs, ty):
			continue
		n += 1
		if ty.begins_with("stone"):
			stone += 1
		if ty.contains("wall") or ty.begins_with("palisade"):
			walls += 1
		if ty == "market_stall":
			market += 1
	return [n, stone, walls, market]


const NOT_BUILDINGS := ["field", "raft", "coracle", "longship", "cave"]   # (1.1: and every makeshift camp thing, Places.makeshift: the camp, tent, campfire, lamps, nest, snare)

## Whether a structure of `type` counts as a building raised (not a grave, a planting, a pile, a
## ruin, a fire or a trap).
static func counts_as_building(defs, type: String) -> bool:
	if type == "" or type in NOT_BUILDINGS or not defs.has("structures", type):
		return false
	var d: Dictionary = defs.get_def("structures", type)
	return d.has("build") and not bool(d.get("makeshift", false)) and not bool(d.get("grave", false)) and not d.has("grows") and not bool(d.get("loose", false)) and not d.has("searches") and not bool(d.get("chest", false))   # (0.99: a chest is furniture)


static var _seed_index := {}   # (while seeding: the structures by id)

static func _structure(world, id: int):
	if id < 0:
		return null
	if not _seed_index.is_empty():
		return _seed_index.get(id)
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


static func _place_of_entity(world, id: int) -> String:
	for k in world.place_ids:
		if int(world.place_ids[k]) == id:
			return String(k)
	return ""


## item -> nutrition, for raw food only: an item no recipe makes out of food (so a cooked meal isn't
## counted again on top of the meat it was made from). Fixed by the data.
static var _raw_defs = null
static var _raw := {}

static func _raw_food(defs) -> Dictionary:
	if defs == null:
		return NONE
	if _raw_defs == defs:
		return _raw
	_raw_defs = defs
	_raw = {}
	var per: Dictionary = Lazy.l(PLACES).item_property(defs, "nutrition")
	var cooked := {}
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var food_in := false
		for i in d.get("inputs", []):
			if i is Dictionary and float(per.get(String(i.get("item", "")), 0.0)) > 0.0:
				food_in = true
				break
		if food_in:
			for o in d.get("outputs", []):
				if o is Dictionary:
					cooked[String(o.get("item", ""))] = true
	for id in per:
		if float(per[id]) > 0.0 and not cooked.has(id):
			_raw[id] = float(per[id])
	return _raw
