extends RefCounted
## 0.45: what the skip screen tells while the years pass (playtest: "Just have the rolling
## commentary in a fixed window. Maybe with a cool cumulative summary? Births, deaths,
## whatever else. Just homestead though"; "I don't need to see people harvesting
## turnips... we could just do season summaries").
##
## View only: it reads the world's event log and history and keeps
## - `lines`: the newest KEEP lines, about the player's village only. People's doings (arrived,
##   born, died, friends, partners, left, learned, built...) are a line each; the routine
##   work (sowing, harvests, things made) is folded into one line a season;
## - `tally`: that village's running totals since the skip began.
## `pump` is called once a frame after the day step has run; it costs a pass over the
## events recorded since the last call. The event log is purged every ten days of what is
## older than World.KEEP_DAYS (45): the screen runs at most MAX_DAYS_A_PUMP days between
## pumps, so nothing it hasn't read is ever purged (and `events_purged` moves the cursor).

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const EventText := preload("res://view/event_text.gd")

const KEEP := 12                  # lines kept: the window shows the newest of them
const MAX_DAYS_A_PUMP := 40       # under World.KEEP_DAYS
const ROUTINE := ["sowed", "harvested", "made"]
## History kinds the commentary leaves out: the routine (folded), and the skip's own bookends.
const QUIET := ["harvested", "skip_began", "skipped", "grew"]
const BOND_WORDS := {"friend": "befriended", "partner": "partnered"}
## 0.82: the people's doings the commentary tells, read from the event log (they were the
## history's before it kept only the main points): what `_person` counts, and the rest of the
## history's main points.
const PEOPLE := {"born": true, "died": true, "came_of_age": true, "joined": true, "settled": true, "taken_in": true, "moved_in": true,
		"left": true, "moved": true, "exodus": true, "bond_formed": true, "built": true, "learned": true, "learned_spell": true,
		"learned_plan": true, "learned_recipe": true, "founded": true, "succeeded": true, "new_character": true, "founded_home": true,
		"bond_ended": true, "turned_out": true, "driven_out": true, "took_in": true, "couple_settled": true, "settled_in": true}

var home := ""                    # the map place id of the village the story is about (0.51: the line's home)
var lines: Array = []             # newest last
var version := 0                  # bumped whenever `lines` or `tally` change
var tally := {}
var _ev := 0
var _purged := 0
var _start := 0
var _seasons := {}                # season index -> {sowed: {crop: fields}, brought: {item: n}, made: {item: n}}
var _cal: Dictionary


## The village whose story the skip tells (0.51): the player's home, else the home of the line's
## last character who had one, else the first place (Villages.line_home).
static func home_place(world) -> String:
	return Villages.line_home(world)


static func season_index(t: int, cal: Dictionary) -> int:
	return Clock.day(t) / int(cal.season_days)


func start(world, defs) -> void:
	_cal = defs.config.calendar
	home = home_place(world)
	_ev = world.events.size()
	_purged = world.events_purged
	_start = world.time
	lines = []
	_seasons = {}
	var now := household(world)
	tally = {"years": 0, "people": now, "most": now, "born": 0, "died": 0, "came_home": 0, "joined": 0, "left": 0,
			"partnered": 0, "befriended": 0, "built": 0, "learned": 0, "sown": 0, "brought_in": 0}
	version += 1


## How many live in that village now.
func household(world) -> int:
	var n := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.alive and Places.home_id(world, e) == home:
			n += 1
	return n


## Reads what the days since the last call wrote. Returns true if anything shown changed.
func pump(world, defs) -> bool:
	var before := version
	_ev = maxi(0, _ev - (world.events_purged - _purged))
	_purged = world.events_purged
	var evs: Array = world.events
	for i in range(_ev, evs.size()):
		var ev: Dictionary = evs[i]
		if ev.kind in ROUTINE:
			_routine(world, defs, ev)
		# 0.82: the history keeps only the main points now (sim/systems/history.gd), so people's
		# doings are read from the event log, by kind
		if PEOPLE.has(ev.kind) and not ev.kind in QUIET and ours(world, ev) and not _part_built(defs, ev):
			_flush_before(season_index(int(ev.t), _cal), defs)
			_person(world, defs, ev)
	_ev = evs.size()
	_flush_before(season_index(world.time, _cal), defs)
	var years := int(float(world.time - _start) / Clock.year_seconds(_cal))
	var now := household(world)
	if years != int(tally.years) or now != int(tally.people):
		tally.years = years
		tally.people = now
		tally.most = maxi(int(tally.most), now)
		version += 1
	return version != before


## A grave's stone, a planting or a bridge's section: built, but never the history's (Building.complete).
static func _part_built(defs, ev: Dictionary) -> bool:
	if ev.kind != "built":
		return false
	var d: Dictionary = defs.get_def("structures", String(ev.data.get("type", "")))
	return bool(d.get("grave", false)) or d.has("grows") or d.has("bridge")


## Whether a history event is that village's: about its place, or someone living there.
func ours(world, ev: Dictionary) -> bool:
	var data: Dictionary = ev.get("data", {})
	if ev.kind == "moved":
		return String(data.get("from", "")) == home or String(data.get("to", "")) == home
	if ev.kind == "exodus":   # 0.52: a group from the village (or, one day, to it)
		return String(data.get("place", "")) == home or String(data.get("to", "")) == home
	if data.has("place") and data.place is String:
		return String(data.place) == home
	for id in ev.get("who", []):
		var e = world.entities.get(int(id))
		if e != null and e.kind == "person" and Places.home_id(world, e) == home:
			return true
	return false


func _routine(world, defs, ev: Dictionary) -> void:
	var who: Array = ev.get("who", [])
	if who.is_empty():
		return
	var e = world.entities.get(int(who[0]))
	var data: Dictionary = ev.get("data", {})
	# 0.50.1: a sowing or harvest says whose home it was for when it happened (the sower may have
	# moved or died before the page is read: settlers come and go in a long skip)
	var of: String = String(data.get("of", "")) if data.has("of") else (Places.home_id(world, e) if e != null else "")
	if of != home or (e != null and e.kind != "person"):   # (1.6: one who sowed for the village and has left the land since still sowed)
		return
	if ev.kind == "made" and (data.has("for") or String(data.get("process", "")) == "folded"
			or defs.get_def("processes", String(data.get("process", ""))).has("crop_work")):
		return   # a hand in someone else's field (it went into their store), the purge's fold, or a harvest's own (counted as brought in)
	var k := season_index(int(ev.t), _cal)
	var b: Dictionary = _seasons.get(k, {"sowed": {}, "brought": {}, "made": {}})
	_seasons[k] = b
	match ev.kind:
		"sowed":
			var crop := String(data.get("crop", ""))
			b.sowed[crop] = int(b.sowed.get(crop, 0)) + 1
			tally.sown = int(tally.sown) + 1
		"harvested":
			for item in data.get("made", {}):
				b.brought[item] = int(b.brought.get(item, 0)) + int(data.made[item])
				tally.brought_in = int(tally.brought_in) + int(data.made[item])
		"made":
			for item in data.get("made", {}):
				b.made[item] = int(b.made.get(item, 0)) + int(data.made[item])
	version += 1


## Writes the season lines for every season before `k` that had routine work.
func _flush_before(k: int, defs) -> void:
	if _seasons.is_empty():
		return
	var ks := _seasons.keys()
	ks.sort()
	for s in ks:
		if s >= k:
			break
		var text := season_line(defs, s, _seasons[s], _cal)
		_seasons.erase(s)
		if text != "":
			_add(s / _cal.seasons.size() + 1, text)


## "Spring: sowed 6 fields of barley and 2 of turnips; brought in 90 turnips." (the year is
## the line's own, beside it).
static func season_line(defs, k: int, b: Dictionary, cal: Dictionary) -> String:
	var parts := PackedStringArray()
	var crops: Array = b.get("sowed", {}).keys()
	crops.sort()
	if not crops.is_empty():
		var bits := PackedStringArray()
		for i in crops.size():
			var n := int(b.sowed[crops[i]])
			var crop := plural(EventText._crop(defs, {"crop": crops[i]}))
			bits.append(("%d field%s of %s" % [n, "" if n == 1 else "s", crop]) if i == 0 else ("%d of %s" % [n, crop]))
		parts.append("sowed " + EventText._join(bits))
	if not b.get("brought", {}).is_empty():
		parts.append("brought in " + _amounts(defs, b.brought))
	if not b.get("made", {}).is_empty():
		parts.append("made " + _amounts(defs, b.made))
	if parts.is_empty():
		return ""
	var season: String = cal.seasons[k % cal.seasons.size()]
	return "%s: %s." % [season.capitalize(), "; ".join(parts)]


static func _amounts(defs, items: Dictionary) -> String:
	var ids := items.keys()
	ids.sort_custom(func(a, b): return int(items[a]) > int(items[b]) or (int(items[a]) == int(items[b]) and String(a) < String(b)))
	var bits := PackedStringArray()
	for id in ids:
		bits.append(defs.count_words(String(id), int(items[id])))   # 0.59: the item's own plural
	return EventText._join(bits)


## Words that don't take an s: "320 barley", "12 milk", "3 turnip seed".
const MASS := ["barley", "milk", "hay", "water", "stone", "ore", "iron", "charcoal", "thatch", "firewood", "meat",
		"fish", "seed", "porridge", "stew", "clothes", "coin", "wool", "flour", "bread"]


## "turnips", "reed capes", "torches"; "barley" and anything already plural stay.
static func plural(label: String) -> String:
	var last := label.get_slice(" ", label.get_slice_count(" ") - 1)
	if last in MASS or last.ends_with("s"):
		return label
	if last.ends_with("ch") or last.ends_with("sh") or last.ends_with("x"):
		return label + "es"
	if last.ends_with("y") and last.length() > 1 and not last[last.length() - 2] in "aeiou":
		return label.substr(0, label.length() - 1) + "ies"
	return label + "s"


func _person(world, defs, ev: Dictionary) -> void:
	var data: Dictionary = ev.get("data", {})
	match ev.kind:
		"born":
			tally.born = int(tally.born) + 1
		"died":
			tally.died = int(tally.died) + 1
		"came_of_age":
			tally.came_home = int(tally.came_home) + 1
		"joined", "settled", "taken_in", "moved_in":
			tally.joined = int(tally.joined) + 1
		"left":
			tally.left = int(tally.left) + 1
		"moved":
			if String(data.get("to", "")) == home:
				tally.joined = int(tally.joined) + 1
			else:
				tally.left = int(tally.left) + 1
		"exodus":   # 0.52: a whole group at once (their children still growing up went too, but weren't counted living here)
			var n: int = (data.get("names", []) as Array).size()
			if String(data.get("to", "")) == home:
				tally.joined = int(tally.joined) + n
			else:
				tally.left = int(tally.left) + n
		"bond_formed":
			var t := String(data.get("type", ""))
			if BOND_WORDS.has(t):
				tally[BOND_WORDS[t]] = int(tally[BOND_WORDS[t]]) + 1
		"built":
			tally.built = int(tally.built) + 1
		"learned", "learned_spell", "learned_plan", "learned_recipe":
			tally.learned = int(tally.learned) + 1
	_add(Clock.year(int(ev.t), _cal), EventText.sentence(ev, world, defs))


## A line: {year, text}.
func _add(year: int, text: String) -> void:
	lines.append({"year": year, "text": text})
	if lines.size() > KEEP:
		lines = lines.slice(lines.size() - KEEP)
	version += 1


## The summary panel's rows: [label, tally key], in reading order (two to a line).
const ROWS := [["Years", "years"], ["Living here", "people"], ["Born", "born"], ["Died", "died"],
		["Came home grown", "came_home"], ["Came to stay", "joined"], ["Left", "left"], ["Partners", "partnered"],
		["Friendships", "befriended"], ["Built", "built"], ["Learned", "learned"], ["Harvested", "brought_in"]]


## [label, value] for each of ROWS.
func tally_rows() -> Array:
	var out := []
	for r in ROWS:
		var v := str(int(tally.get(r[1], 0)))
		if r[1] == "people":
			v = "%d (most %d)" % [int(tally.get("people", 0)), int(tally.get("most", 0))]
		out.append([r[0], v])
	return out


# --- the homestead's history (the Menu's history screen), folded the same way -------------

## 0.45: the history list with each season's harvests at a place in one line ("Year 3,
## autumn  Brackenford brought in 320 barley and 90 turnips."), newest first. Returns strings.
static func history_lines(world, defs, h: Array) -> PackedStringArray:
	var cal: Dictionary = defs.config.calendar
	var out := PackedStringArray()
	var at := {}      # season|place -> [index in out, items]
	for i in range(h.size() - 1, -1, -1):
		var ev: Dictionary = h[i]
		if ev.kind != "harvested":
			out.append(EventText.line(ev, world, defs))
			continue
		var e = world.entities.get(int(ev.who[0])) if not ev.get("who", []).is_empty() else null
		var place := Places.home_id(world, e) if e != null else ""
		var key := "%d|%s" % [season_index(int(ev.t), cal), place]
		if not at.has(key):
			at[key] = [out.size(), {}, int(ev.t), place]
			out.append("")
		var items: Dictionary = at[key][1]
		for item in ev.data.get("made", {}):
			items[item] = int(items.get(item, 0)) + int(ev.data.made[item])
	for key in at:
		var v: Array = at[key]
		var k := season_index(int(v[2]), cal)
		var season: String = cal.seasons[k % cal.seasons.size()]
		var where := EventText._place(world, String(v[3])) if String(v[3]) != "" else "They"
		out[int(v[0])] = "Year %d, %s  %s brought in %s." % [k / cal.seasons.size() + 1, season,
				where.substr(0, 1).to_upper() + where.substr(1), _amounts(defs, v[1]) if not v[1].is_empty() else "the crop"]
	return out
